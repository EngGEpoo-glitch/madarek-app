import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/error/failures.dart';
import '../../../../shared/models/grading_submission.dart';
import '../../../../shared/models/lecture.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../../../../shared/models/parent_report.dart';
import '../../../../shared/models/xp_award.dart';
import '../../../attendance/domain/attendance.dart';
import '../../../teacher_tracking/domain/lecture_tracking.dart';
import '../../domain/repositories/student_profile_repository.dart';
import '../../domain/student_profile.dart';

/// A student's profile from the documents the app already writes.
///
/// Reads, and only reads: the student document (checked against the signed-in
/// teacher before anything else is touched), the lectures and assessments of
/// the student's grade from this teacher, the student's progress and XP
/// subcollections, their hand-ins, and their attendance records — one query
/// each, every one constrained to this teacher. Reading the grade's quizzes
/// in one query replaces the old one-read-per-submitted-quiz lookups, so the
/// per-lecture cards (what exists, what is missing, what closed the full
/// mark) cost the unsubmitted quizzes plus the attendance records, nothing
/// more. The rules allow exactly these reads for the student's own teacher
/// and refuse them for everyone else, so no rule change is needed.
class FirestoreStudentProfileRepository implements StudentProfileRepository {
  FirestoreStudentProfileRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  Future<StudentProfile> getStudentProfile(String studentId) async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');
    if (studentId.trim().isEmpty) {
      throw const AppFailure('تعذر تحديد الطالب.');
    }

    try {
      final roleData =
          (await _firestore.collection('users').doc(user.uid).get()).data();
      if (roleData?['role'] != 'teacher') {
        throw const AppFailure('ملف الطالب متاح للمدرس فقط.');
      }

      final studentDocument = await _firestore
          .collection('students')
          .doc(studentId)
          .get();
      final studentData = studentDocument.data();
      // Another teacher's student is refused here, before any of their data
      // is read, and the rules refuse the same reads on the server.
      if (studentData == null || studentData['teacherId'] != user.uid) {
        throw const AppFailure('هذا الطالب ليس من طلابك.');
      }
      final student = ParentReportStudent(
        id: studentDocument.id,
        name: (studentData['name'] as String?)?.trim().isNotEmpty == true
            ? (studentData['name'] as String).trim()
            : 'طالب',
        grade: (studentData['grade'] as num?)?.toInt() ?? 0,
        parentPhone: (studentData['parentPhone'] as String?)?.trim() ?? '',
        deviceId: (studentData['deviceId'] as String?)?.trim() ?? '',
        joinedAt: studentData['createdAt'] is Timestamp
            ? (studentData['createdAt'] as Timestamp).toDate()
            : null,
      );

      // The same two-equality query the student lecture list already uses:
      // this teacher's lectures for this student's grade, no new index.
      final lecturesSnapshot = await _firestore
          .collection('lectures')
          .where('teacherId', isEqualTo: user.uid)
          .where('grade', isEqualTo: student.grade)
          .get();
      final lectures = lecturesSnapshot.docs
          .map(
            (document) => Lecture.fromJson({
              ...document.data(),
              'id': document.id,
              if (document.data()['createdAt'] is Timestamp)
                'createdAt': (document.data()['createdAt'] as Timestamp)
                    .toDate(),
            }),
          )
          .toList();

      final progressSnapshot = await _firestore
          .collection('students')
          .doc(studentId)
          .collection('progress')
          .get();
      final watchRecords = [
        for (final document in progressSnapshot.docs)
          LectureWatchRecord(
            lectureId: document.id,
            watchedPercent:
                (document.data()['watchedPercent'] as num?)?.toDouble() ?? 0,
            completed: document.data()['completed'] == true,
            updatedAt: document.data()['updatedAt'] is Timestamp
                ? (document.data()['updatedAt'] as Timestamp).toDate()
                : null,
          ),
      ];

      final xpSnapshot = await _firestore
          .collection('students')
          .doc(studentId)
          .collection('xpAwards')
          .get();
      final xp = XpSummary.fromAwards([
        for (final document in xpSnapshot.docs)
          XpAward.fromMap(document.id, document.data()),
      ]);

      // The grade's assessments in one query: the cards need what exists
      // (and its total and creation date), not only what was handed in.
      final quizzesSnapshot = await _firestore
          .collection('quizzes')
          .where('teacherId', isEqualTo: user.uid)
          .where('grade', isEqualTo: student.grade)
          .get();
      final assessments = <LectureAssessment>[];
      final byQuizId = <String, LectureAssessment>{};
      for (final document in quizzesSnapshot.docs) {
        final data = document.data();
        if (data['teacherId'] != user.uid) continue;
        final assessment = LectureAssessment(
          quizId: document.id,
          lectureId: data['lectureId'] as String? ?? '',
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

      // The teacher constraint is part of the query, not just a filter
      // after it: the rules allow a teacher to read a submission only when
      // it is theirs, and a list query is refused unless its constraints
      // prove every matching document satisfies the rule.
      final submissionsSnapshot = await _firestore
          .collection('submissions')
          .where('studentId', isEqualTo: studentId)
          .where('teacherId', isEqualTo: user.uid)
          .get();
      final submissions = <GradingSubmission>[];
      for (final document in submissionsSnapshot.docs) {
        final data = document.data();
        if (data['teacherId'] != user.uid) continue;
        final quizId = data['quizId'] as String? ?? '';
        final assessment = byQuizId[quizId];
        submissions.add(
          GradingSubmission(
            id: document.id,
            quizId: quizId,
            lectureId:
                data['lectureId'] as String? ?? assessment?.lectureId ?? '',
            studentId: studentId,
            studentName: '',
            quizTitle:
                data['quizTitle'] as String? ??
                assessment?.title ??
                'اختبار لم يعد متاحًا',
            // A hand-in whose quiz was deleted keeps the old fallback
            // type; it still counts in the parent report as before.
            type: assessment?.type ?? QuizType.exam,
            totalScore:
                (data['totalScore'] as num?)?.toInt() ??
                assessment?.totalScore ??
                0,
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

      final attendanceSnapshot = await _firestore
          .collection('attendance')
          .where('teacherId', isEqualTo: user.uid)
          .where('studentId', isEqualTo: studentId)
          .get();
      final attendanceRecords = [
        for (final document in attendanceSnapshot.docs)
          if (document.data()['teacherId'] == user.uid)
            AttendanceRecord(
              studentId: studentId,
              lectureId: document.data()['lectureId'] as String? ?? '',
              teacherId: user.uid,
              studentName: document.data()['studentName'] as String? ?? '',
              grade: (document.data()['grade'] as num?)?.toInt() ?? 0,
              centerName: document.data()['centerName'] as String? ?? '',
              recordedAt: document.data()['createdAt'] is Timestamp
                  ? (document.data()['createdAt'] as Timestamp).toDate()
                  : null,
            ),
      ];

      return StudentProfile(
        student: student,
        lectures: lectures,
        watchRecords: watchRecords,
        submissions: submissions,
        xp: xp,
        assessments: assessments,
        attendanceRecords: attendanceRecords,
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل ملف الطالب.');
    } on FormatException catch (error) {
      throw AppFailure(error.message);
    }
  }
}
