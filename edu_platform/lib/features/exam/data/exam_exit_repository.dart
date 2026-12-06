import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/data/user_profile_cache.dart';

/// Records that a student left an exam, so the teacher can see it.
///
/// One document per exit under `students/{studentId}/examExits/{quizId}_{n}`.
/// The rules let the student create those documents and never update or delete
/// them, so an exit that was recorded stays recorded; the id carries the quiz
/// and the exit number, so the same exit cannot be written twice.
abstract class ExamExitRepository {
  Future<void> recordExit({required String quizId, required int exitNumber});

  /// How many times the student left this quiz.
  ///
  /// Null when the exits could not be read, which the teacher's screen shows
  /// differently from zero: "could not load" is not the same as "did not leave".
  Future<int?> countExits({required String studentId, required String quizId});
}

class FirestoreExamExitRepository implements ExamExitRepository {
  FirestoreExamExitRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  Future<void> recordExit({
    required String quizId,
    required int exitNumber,
  }) async {
    final studentId = await _currentStudentId();
    final teacherId = await _teacherId(studentId);
    await _exits(studentId).doc('${quizId}_$exitNumber').set({
      'quizId': quizId,
      'exitNumber': exitNumber,
      'teacherId': teacherId,
      'exitedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: false));
  }

  @override
  Future<int?> countExits({
    required String studentId,
    required String quizId,
  }) async {
    try {
      final snapshot = await _exits(studentId)
          .where('quizId', isEqualTo: quizId)
          .get();
      return snapshot.docs.length;
    } on FirebaseException {
      return null;
    }
  }

  CollectionReference<Map<String, dynamic>> _exits(String studentId) =>
      _firestore.collection('students').doc(studentId).collection('examExits');

  Future<String> _currentStudentId() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('لا يوجد مستخدم مسجل الدخول.');
    final profile = await userProfileCache.profileFor(_firestore, uid);
    final studentId = profile['studentId'] as String?;
    if (studentId == null || studentId.isEmpty) {
      throw StateError('لا يوجد ملف طالب لهذا الحساب.');
    }
    return studentId;
  }

  Future<String> _teacherId(String studentId) async {
    final snapshot = await _firestore
        .collection('students')
        .doc(studentId)
        .get();
    return (snapshot.data()?['teacherId'] as String?) ?? '';
  }
}

/// Used by tests and by the mock flows: keeps the counts in memory.
class InMemoryExamExitRepository implements ExamExitRepository {
  final _counts = <String, int>{};

  @override
  Future<void> recordExit({
    required String quizId,
    required int exitNumber,
  }) async {
    _counts[quizId] = exitNumber;
  }

  @override
  Future<int?> countExits({
    required String studentId,
    required String quizId,
  }) async => _counts[quizId] ?? 0;
}

final examExitRepositoryProvider = Provider<ExamExitRepository>(
  (ref) => FirestoreExamExitRepository(),
);
