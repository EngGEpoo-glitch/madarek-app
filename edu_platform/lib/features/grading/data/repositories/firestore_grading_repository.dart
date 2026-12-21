import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/services/batched_loader.dart';
import '../../../../shared/models/grading_submission.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../../domain/repositories/grading_repository.dart';

/// Grading against Firestore.
///
/// Submissions are read by filtering on `teacherId` alone, which the rules
/// already allow and which needs no composite index. The quiz document carries
/// the questions; for exams and homework the answer key lives in the
/// teacher-only `answerKey` subcollection and is merged in for the grading
/// screen only.
class FirestoreGradingRepository implements GradingRepository {
  FirestoreGradingRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  Future<GradingQueuePage> getSubmissionsToGrade({
    int pageSize = GradingRepository.pageSize,
    String? cursor,
  }) async {
    final teacherId = await _requireTeacherId();
    try {
      // Pages follow the document id, the one order every query has without an
      // index, and the page is sorted for the teacher after the read.
      final Query<Map<String, dynamic>> ordered = _firestore
          .collection('submissions')
          .where('teacherId', isEqualTo: teacherId)
          .orderBy('__name__');
      final query = cursor == null || cursor.isEmpty
          ? ordered.limit(pageSize + 1)
          : ordered.startAfter([cursor]).limit(pageSize + 1);
      final snapshot = await query.get();
      final documents = snapshot.docs.take(pageSize).toList();
      final hasMore = snapshot.docs.length > pageSize;

      final quizIds = <String>[];
      final studentIds = <String>[];
      for (final document in documents) {
        final data = document.data();
        final quizId = data['quizId'];
        if (quizId is! String || quizId.isEmpty) continue;
        quizIds.add(quizId);
        final studentId = data['studentId'] as String? ?? '';
        if (studentId.isNotEmpty) studentIds.add(studentId);
      }
      // One read per distinct quiz and student, overlapping instead of one
      // after another, so the queue opens after a few round trips rather than
      // one per submission.
      final quizzes = await loadEach<LectureQuiz?>(quizIds, _loadQuiz);
      final studentNames = await loadEach<String>(studentIds, _loadStudentName);

      final submissions = <GradingSubmission>[];
      for (final document in documents) {
        final data = document.data();
        final quizId = data['quizId'];
        if (quizId is! String || quizId.isEmpty) continue;
        final quiz = quizzes[quizId];
        // Practice is marked on the device and may be retaken: it is training,
        // not work waiting for the teacher. A submission whose quiz can no
        // longer be read keeps its place in the queue rather than being guessed
        // at.
        if (quiz != null && quiz.type == QuizType.quiz) continue;
        final studentId = data['studentId'] as String? ?? '';
        final submittedAt = data['submittedAt'];
        final gradedAt = data['gradedAt'];
        submissions.add(
          GradingSubmission(
            id: document.id,
            quizId: quizId,
            lectureId: data['lectureId'] as String? ?? quiz?.lectureId ?? '',
            studentId: studentId,
            studentName: studentNames[studentId] ?? 'طالب',
            quizTitle:
                data['quizTitle'] as String? ??
                quiz?.title ??
                'اختبار لم يعد متاحًا',
            type: quiz?.type ?? QuizType.quiz,
            totalScore:
                (data['totalScore'] as num?)?.toInt() ?? quiz?.totalScore ?? 0,
            // The list does not need the questions or the answers, only the
            // state of the submission; the grading screen loads those.
            questions: const [],
            answers: const {},
            score: (data['score'] as num?)?.toInt(),
            submittedAt: submittedAt is Timestamp ? submittedAt.toDate() : null,
            gradedAt: gradedAt is Timestamp ? gradedAt.toDate() : null,
          ),
        );
      }

      submissions.sort((left, right) {
        if (left.isGraded != right.isGraded) return left.isGraded ? 1 : -1;
        final leftDate = left.submittedAt;
        final rightDate = right.submittedAt;
        if (leftDate == null && rightDate == null) return 0;
        if (leftDate == null) return 1;
        if (rightDate == null) return -1;
        return rightDate.compareTo(leftDate);
      });
      return GradingQueuePage(
        submissions: submissions,
        hasMore: hasMore,
        cursor: documents.isEmpty ? cursor : documents.last.id,
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل التسليمات.');
    }
  }

  @override
  Future<List<GradingSubmission>> getStudentSubmissions(
    String studentId,
  ) async {
    final teacherId = await _requireTeacherId();
    if (studentId.isEmpty) return const [];
    try {
      // The teacher constraint is part of the query, not just a filter after
      // it: the rules allow a teacher to read a submission only when it is
      // theirs, and a list query is refused unless its constraints prove
      // every matching document satisfies the rule. Filtering on studentId
      // alone cannot prove that, so the read was refused on the server.
      final snapshot = await _firestore
          .collection('submissions')
          .where('studentId', isEqualTo: studentId)
          .where('teacherId', isEqualTo: teacherId)
          .get();
      final quizIds = <String>[];
      for (final document in snapshot.docs) {
        final quizId = document.data()['quizId'];
        if (quizId is String && quizId.isNotEmpty) quizIds.add(quizId);
      }
      final quizzes = await loadEach<LectureQuiz?>(quizIds, _loadQuiz);

      final submissions = <GradingSubmission>[];
      for (final document in snapshot.docs) {
        final data = document.data();
        if (data['teacherId'] != teacherId) continue;
        final quizId = data['quizId'] as String? ?? '';
        final quiz = quizzes[quizId];
        submissions.add(
          GradingSubmission(
            id: document.id,
            quizId: quizId,
            lectureId: data['lectureId'] as String? ?? quiz?.lectureId ?? '',
            studentId: studentId,
            studentName: '',
            quizTitle:
                data['quizTitle'] as String? ??
                quiz?.title ??
                'اختبار لم يعد متاحًا',
            type: quiz?.type ?? QuizType.exam,
            totalScore:
                (data['totalScore'] as num?)?.toInt() ?? quiz?.totalScore ?? 0,
            questions: const [],
            answers: const {},
            score: (data['score'] as num?)?.toInt(),
            submittedAt: data['submittedAt'] is Timestamp
                ? (data['submittedAt'] as Timestamp).toDate()
                : null,
            gradedAt: data['gradedAt'] is Timestamp
                ? (data['gradedAt'] as Timestamp).toDate()
                : null,
          ),
        );
      }
      submissions.sort((left, right) {
        final leftDate = left.submittedAt;
        final rightDate = right.submittedAt;
        if (leftDate == null && rightDate == null) return 0;
        if (leftDate == null) return 1;
        if (rightDate == null) return -1;
        return rightDate.compareTo(leftDate);
      });
      return submissions;
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل درجات الطالب.');
    }
  }

  @override
  Future<GradingSubmission> getSubmission(String submissionId) async {
    final teacherId = await _requireTeacherId();
    try {
      final snapshot = await _firestore
          .collection('submissions')
          .doc(submissionId)
          .get();
      final data = snapshot.data();
      if (data == null) throw const AppFailure('هذا التسليم غير موجود.');
      if (data['teacherId'] != teacherId) {
        throw const AppFailure('هذا التسليم ليس من محاضراتك.');
      }

      final quizId = data['quizId'] as String? ?? '';
      final quizVersion = (data['quizVersion'] as num?)?.toInt() ?? 1;
      // Grade the version this student answered. If the teacher edited the
      // quiz after the hand-in, the archived questions and key are the ones
      // the answers belong to; the current quiz is for students who have
      // not handed in yet.
      final archived = await _loadArchivedVersion(quizId, quizVersion);
      final quiz = archived?.quiz ?? await _loadQuiz(quizId);
      final answerKey =
          archived?.answerKey ?? await _loadAnswerKey(quizId, quiz);
      final questions = [
        for (final question in quiz?.questions ?? const <QuizQuestion>[])
          question.correctAnswer.isEmpty && answerKey.containsKey(question.id)
              ? question.withCorrectAnswer(answerKey[question.id]!)
              : question,
      ];

      final answers = <String, String>{};
      final rawAnswers = data['answers'];
      if (rawAnswers is Map) {
        for (final entry in rawAnswers.entries) {
          final key = entry.key;
          final value = entry.value;
          if (key is String && value is String) answers[key] = value;
        }
      }

      final questionScores = <String, int>{};
      final rawScores = data['questionScores'];
      if (rawScores is Map) {
        for (final entry in rawScores.entries) {
          final key = entry.key;
          final value = entry.value;
          if (key is String && value is num) {
            questionScores[key] = value.toInt();
          }
        }
      }

      final studentId = data['studentId'] as String? ?? '';
      final submittedAt = data['submittedAt'];
      final gradedAt = data['gradedAt'];
      return GradingSubmission(
        id: snapshot.id,
        quizId: quizId,
        lectureId: data['lectureId'] as String? ?? quiz?.lectureId ?? '',
        studentId: studentId,
        studentName: await _loadStudentName(studentId),
        quizTitle:
            data['quizTitle'] as String? ??
            quiz?.title ??
            'اختبار لم يعد متاحًا',
        type: quiz?.type ?? QuizType.quiz,
        totalScore:
            (data['totalScore'] as num?)?.toInt() ?? quiz?.totalScore ?? 0,
        questions: questions,
        quizVersion: quizVersion,
        answers: answers,
        score: (data['score'] as num?)?.toInt(),
        submittedAt: submittedAt is Timestamp ? submittedAt.toDate() : null,
        gradedAt: gradedAt is Timestamp ? gradedAt.toDate() : null,
        questionScores: questionScores,
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل التسليم.');
    }
  }

  @override
  Future<void> saveGrades({
    required String submissionId,
    required Map<String, int> questionScores,
  }) async {
    final teacherId = await _requireTeacherId();
    try {
      final reference = _firestore.collection('submissions').doc(submissionId);
      final snapshot = await reference.get();
      final data = snapshot.data();
      if (data == null) throw const AppFailure('هذا التسليم غير موجود.');
      if (data['teacherId'] != teacherId) {
        throw const AppFailure('هذا التسليم ليس من محاضراتك.');
      }
      final totalScore = (data['totalScore'] as num?)?.toInt() ?? 0;
      final score = questionScores.values.fold<int>(
        0,
        (total, mark) => total + mark,
      );
      if (questionScores.values.any((mark) => mark < 0) || score > totalScore) {
        throw const AppFailure('مجموع الدرجات خارج حدود الاختبار.');
      }
      // `score` is the grade the student's results screen reads, and `gradedAt`
      // is what tells a graded submission from a waiting one. The rules allow a
      // teacher to change exactly these three fields on their own submissions.
      final batch = _firestore.batch()
        ..update(reference, {
          'questionScores': questionScores,
          'score': score,
          'gradedAt': FieldValue.serverTimestamp(),
        });
      // Grading is what opens the next lecture when this assessment gates it:
      // more than 70% passes, 70% or less keeps it locked. The receipt is
      // written in the same batch, and the rules check it against the grade.
      final studentId = data['studentId'];
      final lectureId = data['lectureId'];
      if (studentId is String && lectureId is String && lectureId.isNotEmpty) {
        batch.set(
          _firestore
              .collection('students')
              .doc(studentId)
              .collection('quizGates')
              .doc(lectureId),
          {
            'studentId': studentId,
            'lectureId': lectureId,
            'quizId': data['quizId'],
            'submissionId': submissionId,
            'score': score,
            'totalScore': totalScore,
            'passed': totalScore > 0 && score * 10 > totalScore * 7,
            'updatedAt': FieldValue.serverTimestamp(),
          },
        );
      }
      await batch.commit();
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر حفظ الدرجات.');
    }
  }

  Future<String> _requireTeacherId() async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');
    try {
      final data = (await _firestore.collection('users').doc(user.uid).get())
          .data();
      if (data?['role'] != 'teacher') {
        throw const AppFailure('التصحيح متاح للمدرس فقط.');
      }
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر التحقق من الحساب.');
    }
    return user.uid;
  }

  Future<LectureQuiz?> _loadQuiz(String quizId) async {
    if (quizId.isEmpty) return null;
    try {
      final snapshot = await _firestore.collection('quizzes').doc(quizId).get();
      final data = snapshot.data();
      if (data == null) return null;
      return LectureQuiz(
        id: snapshot.id,
        lectureId: data['lectureId'] as String? ?? '',
        teacherId: data['teacherId'] as String? ?? '',
        title: data['title'] as String? ?? '',
        type: quizTypeFromString(data['type'] as String?),
        timeLimitMinutes: (data['timeLimitMinutes'] as num?)?.toInt() ?? 0,
        randomizeQuestions: data['randomizeQuestions'] == true,
        totalScore: (data['totalScore'] as num?)?.toInt() ?? 0,
        questions: _parseQuestions(data['questions']),
        version: (data['version'] as num?)?.toInt() ?? 1,
      );
    } on FirebaseException {
      return null;
    }
  }

  /// The archived copy of [version], or null when the quiz still is that
  /// version (nothing was edited after this hand-in) or the archive cannot
  /// be read, in which case grading falls back to the current quiz exactly
  /// as it did before editing existed.
  Future<({LectureQuiz quiz, Map<String, String> answerKey})?>
  _loadArchivedVersion(String quizId, int version) async {
    if (quizId.isEmpty) return null;
    try {
      final snapshot = await _firestore
          .collection('quizzes')
          .doc(quizId)
          .collection('versions')
          .doc('$version')
          .get();
      final data = snapshot.data();
      if (data == null) return null;
      final rawKey = data['answerKey'];
      return (
        quiz: LectureQuiz(
          id: quizId,
          lectureId: '',
          teacherId: '',
          title: data['title'] as String? ?? '',
          type: quizTypeFromString(data['type'] as String?),
          timeLimitMinutes: (data['timeLimitMinutes'] as num?)?.toInt() ?? 0,
          randomizeQuestions: data['randomizeQuestions'] == true,
          totalScore: (data['totalScore'] as num?)?.toInt() ?? 0,
          questions: _parseQuestions(data['questions']),
          version: version,
        ),
        answerKey: {
          if (rawKey is Map)
            for (final entry in rawKey.entries)
              if (entry.key is String && entry.value is String)
                entry.key as String: entry.value as String,
        },
      );
    } on FirebaseException {
      return null;
    }
  }

  Future<Map<String, String>> _loadAnswerKey(
    String quizId,
    LectureQuiz? quiz,
  ) async {
    if (quizId.isEmpty || quiz == null || quiz.type == QuizType.quiz) {
      return const {};
    }
    try {
      final snapshot = await _firestore
          .collection('quizzes')
          .doc(quizId)
          .collection('answerKey')
          .get();
      final key = <String, String>{};
      for (final document in snapshot.docs) {
        final answer = document.data()['answer'];
        if (answer is String && answer.isNotEmpty) {
          key[document.id] = answer;
        }
      }
      return key;
    } on FirebaseException {
      // A missing key is not fatal: the teacher still sees the student's answer
      // and can mark it, only without the model answer next to it.
      return const {};
    }
  }

  Future<String> _loadStudentName(String studentId) async {
    if (studentId.isEmpty) return 'طالب';
    try {
      final data =
          (await _firestore.collection('students').doc(studentId).get()).data();
      final name = data?['name'];
      if (name is String && name.trim().isNotEmpty) return name.trim();
    } on FirebaseException {
      // The submission is still gradable without the student's name.
    }
    return 'طالب';
  }

  List<QuizQuestion> _parseQuestions(dynamic value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map(
          (question) =>
              QuizQuestion.fromJson(Map<String, dynamic>.from(question)),
        )
        .toList(growable: false);
  }
}
