import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/error/failures.dart';
import '../../../../shared/models/lecture.dart';
import '../../../../shared/models/parent_report.dart';
import '../../../../shared/models/xp_award.dart';
import '../../../grading/domain/repositories/grading_repository.dart';
import '../../domain/repositories/student_profile_repository.dart';
import '../../domain/student_profile.dart';

/// A student's profile from the documents the app already writes.
///
/// Reads, and only reads: the student document (checked against the signed-in
/// teacher before anything else is touched), the lectures of the student's
/// grade from this teacher, the student's progress and XP subcollections, and
/// their handed-in assessments through the grading repository, which already
/// filters submissions to this teacher. The rules allow exactly these reads
/// for the student's own teacher and refuse them for everyone else, so no
/// rule change is needed for this screen.
class FirestoreStudentProfileRepository implements StudentProfileRepository {
  FirestoreStudentProfileRepository({
    required GradingRepository gradingRepository,
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) : _gradingRepository = gradingRepository,
       _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance;

  final GradingRepository _gradingRepository;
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
      final roleData = (await _firestore
              .collection('users')
              .doc(user.uid)
              .get())
          .data();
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

      final submissions = await _gradingRepository.getStudentSubmissions(
        studentId,
      );

      return StudentProfile(
        student: student,
        lectures: lectures,
        watchRecords: watchRecords,
        submissions: submissions,
        xp: xp,
      );
    } on AppFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل ملف الطالب.');
    } on FormatException catch (error) {
      throw AppFailure(error.message);
    }
  }
}
