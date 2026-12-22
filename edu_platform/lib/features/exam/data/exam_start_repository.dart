import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user_profile_cache.dart';
import '../../../core/error/failures.dart';

/// When a timed assessment was opened, and whether it was handed in already.
///
/// One document per assessment under `students/{studentId}/examStarts/{quizId}`.
/// The rules let the student create it once, with the server's clock, and never
/// update or delete it, so the moment an assessment was opened cannot be moved
/// later. The time limit is measured from this document rather than from the
/// phone's own timer, which the student controls.
class ExamStart {
  const ExamStart({
    this.startedAt,
    this.alreadySubmitted = false,
    this.attemptsUsed = 0,
    this.previousAnswers = const {},
  });

  /// The server time the assessment was first opened.
  final DateTime? startedAt;

  /// True when this student has handed this assessment in and has no
  /// attempt left. Homework with attempts remaining is not "already
  /// submitted": the student may open it again and hand it in again.
  final bool alreadySubmitted;

  /// Hand-ins already spent, for homework that allows more than one.
  final int attemptsUsed;

  /// The answers of the last hand-in, so a homework retry starts from
  /// what the student already wrote instead of a blank page.
  final Map<String, String> previousAnswers;

  /// Seconds left in an assessment with [timeLimitMinutes], measured from
  /// [startedAt] on the server's clock. Zero once the time is up, and null when
  /// the assessment has no time limit at all.
  int? remainingSeconds({
    required int timeLimitMinutes,
    required DateTime now,
  }) {
    final start = startedAt;
    if (timeLimitMinutes <= 0) return null;
    if (start == null) return timeLimitMinutes * 60;
    final deadline = start.add(Duration(minutes: timeLimitMinutes));
    final left = deadline.difference(now).inSeconds;
    return left > 0 ? left : 0;
  }
}

abstract class ExamStartRepository {
  /// Records that the student opened this assessment now, or returns the start
  /// that is already recorded. [teacherId] is the teacher who owns the quiz.
  Future<ExamStart> startOrResume({
    required String quizId,
    required String teacherId,
    int maxAttempts = 1,
  });
}

class FirestoreExamStartRepository implements ExamStartRepository {
  FirestoreExamStartRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  Future<ExamStart> startOrResume({
    required String quizId,
    required String teacherId,
    int maxAttempts = 1,
  }) async {
    final studentId = await _currentStudentId();
    final handed = await _handedIn(studentId, quizId);
    final alreadySubmitted =
        handed.attemptsUsed > 0 && handed.attemptsUsed >= maxAttempts;
    final startRef = _starts(studentId).doc(quizId);

    final existing = await startRef.get();
    final existingAt = existing.data()?['startedAt'];
    if (existingAt is Timestamp) {
      return ExamStart(
        startedAt: existingAt.toDate(),
        alreadySubmitted: alreadySubmitted,
        attemptsUsed: handed.attemptsUsed,
        previousAnswers: handed.answers,
      );
    }

    try {
      await startRef.set({
        'quizId': quizId,
        'teacherId': teacherId,
        'startedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (error) {
      // Another device, or a retry after a slow first write, may have created
      // the start first. Its time is the one that counts, so read it back
      // instead of failing. If nothing is there, the refusal was for some other
      // reason and the student has to be told, not handed a running clock.
      if (error.code != 'permission-denied') rethrow;
    }

    // Read the time back: the server stamped it, not the phone.
    final written = await startRef.get();
    final writtenAt = written.data()?['startedAt'];
    if (writtenAt is! Timestamp) {
      throw const AppFailure(
        'تعذر بدء الاختبار: لم يُسجَّل وقت البداية، ومن غير تسجيله لا يمكن '
        'تسليم الإجابات. تحقق من اتصالك وحاول مرة أخرى.',
      );
    }
    return ExamStart(
      startedAt: writtenAt.toDate(),
      alreadySubmitted: alreadySubmitted,
      attemptsUsed: handed.attemptsUsed,
      previousAnswers: handed.answers,
    );
  }

  /// The hand-in this student already made, if any: how many attempts it
  /// spent and the answers it carried.
  ///
  /// The id of a submission carries the student and the quiz, so the common
  /// case is one read. Submissions written before that id existed have random
  /// ids, so the student's own submissions are checked for the quiz too; one
  /// of those is a single spent attempt by definition.
  Future<({int attemptsUsed, Map<String, String> answers})> _handedIn(
    String studentId,
    String quizId,
  ) async {
    try {
      final direct = await _firestore
          .collection('submissions')
          .doc('${studentId}_$quizId')
          .get();
      if (direct.exists) {
        final data = direct.data() ?? const <String, dynamic>{};
        final answers = data['answers'];
        return (
          attemptsUsed: (data['attemptCount'] as num?)?.toInt() ?? 1,
          answers: answers is Map
              ? {
                  for (final entry in answers.entries)
                    if (entry.key is String && entry.value is String)
                      entry.key as String: entry.value as String,
                }
              : const <String, String>{},
        );
      }
      final mine = await _firestore
          .collection('submissions')
          .where('studentId', isEqualTo: studentId)
          .get();
      final legacy = mine.docs.any((doc) => doc.data()['quizId'] == quizId);
      return (attemptsUsed: legacy ? 1 : 0, answers: const <String, String>{});
    } on FirebaseException {
      // A failed check must not keep a student out of an assessment; the rules
      // still refuse a hand-in past the attempts allowed.
      return (attemptsUsed: 0, answers: const <String, String>{});
    }
  }

  /// The students/{id} document that belongs to the signed-in account.
  Future<String> _currentStudentId() async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');
    final profile = await userProfileCache.profileFor(_firestore, user.uid);
    final studentId = profile['studentId'];
    if (profile['role'] != 'student' ||
        studentId is! String ||
        studentId.isEmpty) {
      throw const AppFailure('بدء الاختبار متاح للطالب فقط.');
    }
    return studentId;
  }

  CollectionReference<Map<String, dynamic>> _starts(String studentId) =>
      _firestore.collection('students').doc(studentId).collection('examStarts');
}

/// Used by tests and by the mock flows: a start that never touches the network.
class InMemoryExamStartRepository implements ExamStartRepository {
  InMemoryExamStartRepository({
    this.startedAt,
    this.alreadySubmitted = false,
    this.attemptsUsed = 0,
    this.previousAnswers = const {},
  });

  DateTime? startedAt;
  bool alreadySubmitted;
  int attemptsUsed;
  Map<String, String> previousAnswers;

  /// The assessments this repository was asked to open, in order, so a test can
  /// show that a practice quiz never asks for a recorded start.
  final started = <String>[];

  @override
  Future<ExamStart> startOrResume({
    required String quizId,
    required String teacherId,
    int maxAttempts = 1,
  }) async {
    started.add(quizId);
    return ExamStart(
      startedAt: startedAt ??= DateTime.now(),
      alreadySubmitted:
          alreadySubmitted || (attemptsUsed > 0 && attemptsUsed >= maxAttempts),
      attemptsUsed: attemptsUsed,
      previousAnswers: previousAnswers,
    );
  }
}

final examStartRepositoryProvider = Provider<ExamStartRepository>(
  (ref) => FirestoreExamStartRepository(),
);
