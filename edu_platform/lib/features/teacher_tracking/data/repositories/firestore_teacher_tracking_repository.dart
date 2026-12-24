import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/error/failures.dart';
import '../../../../shared/models/grading_submission.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../../domain/lecture_tracking.dart';
import '../../domain/repositories/teacher_tracking_repository.dart';

/// Lecture tracking from Firestore, at Spark prices.
///
/// Two queries per lecture, and nothing else:
/// - `quizzes` where lectureId + teacherId: the lecture's كويز/واجب/امتحان
///   (at most a handful of documents), and
/// - `submissions` where teacherId + lectureId: every hand-in for the
///   lecture in one read set, all three types together.
///
/// Tab switches, filters and search then run locally over those documents.
/// Attendance is read separately, only when its tab is opened, through the
/// existing attendance repository. Both queries carry the teacher
/// constraint the rules require, so another teacher's lecture reads as
/// empty/refused on the server, never as data. No student document is
/// read here at all: names and grades come from the students page list
/// already in memory, and no phone or email is touched.
class FirestoreTeacherTrackingRepository implements TeacherTrackingRepository {
  FirestoreTeacherTrackingRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  Future<LectureTrackingData> getLectureTracking(String lectureId) async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول من جديد.');
    if (lectureId.trim().isEmpty) {
      throw const AppFailure('تعذر تحديد المحاضرة.');
    }
    try {
      final quizzesSnapshot = await _firestore
          .collection('quizzes')
          .where('lectureId', isEqualTo: lectureId)
          .where('teacherId', isEqualTo: user.uid)
          .get();
      final assessments = <LectureAssessment>[];
      final byQuizId = <String, LectureAssessment>{};
      for (final document in quizzesSnapshot.docs) {
        final data = document.data();
        if (data['teacherId'] != user.uid) continue;
        final assessment = LectureAssessment(
          quizId: document.id,
          lectureId: lectureId,
          title: data['title'] as String? ?? '',
          type: quizTypeFromString(data['type'] as String?),
          totalScore: (data['totalScore'] as num?)?.toInt() ?? 0,
          createdAt: data['createdAt'] is Timestamp
              ? (data['createdAt'] as Timestamp).toDate()
              : null,
        );
        assessments.add(assessment);
        byQuizId[assessment.quizId] = assessment;
      }

      final submissionsSnapshot = await _firestore
          .collection('submissions')
          .where('teacherId', isEqualTo: user.uid)
          .where('lectureId', isEqualTo: lectureId)
          .get();
      final submissions = <GradingSubmission>[];
      for (final document in submissionsSnapshot.docs) {
        final data = document.data();
        if (data['teacherId'] != user.uid) continue;
        final quizId = data['quizId'] as String? ?? '';
        final assessment = byQuizId[quizId];
        // A hand-in whose assessment was deleted has no tab to sit in;
        // guessing its type would invent a result, so it stays out.
        if (assessment == null) continue;
        submissions.add(
          GradingSubmission(
            id: document.id,
            quizId: quizId,
            lectureId: lectureId,
            studentId: data['studentId'] as String? ?? '',
            // Names come from the students list the page already holds;
            // the submission document carries none and none is fetched.
            studentName: '',
            quizTitle: data['quizTitle'] as String? ?? assessment.title,
            type: assessment.type,
            totalScore:
                (data['totalScore'] as num?)?.toInt() ?? assessment.totalScore,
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
      return LectureTrackingData(
        assessments: assessments,
        submissions: submissions,
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل متابعة المحاضرة.');
    }
  }
}
