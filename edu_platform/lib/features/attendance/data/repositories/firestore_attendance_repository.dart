import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/data/user_profile_cache.dart';
import '../../../../core/error/failures.dart';
import '../../domain/attendance.dart';
import '../../domain/repositories/attendance_repository.dart';

class FirestoreAttendanceRepository implements AttendanceRepository {
  FirestoreAttendanceRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  Future<({String studentId, String teacherId})> _studentContext(
    String lectureId,
  ) async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول من جديد.');
    final profile = await userProfileCache.profileFor(_firestore, user.uid);
    final studentId = profile['studentId'];
    if (profile['role'] != 'student' ||
        studentId is! String ||
        studentId.isEmpty) {
      throw const AppFailure('تسجيل الحضور متاح لحساب الطالب فقط.');
    }
    final student = await _firestore
        .collection('students')
        .doc(studentId)
        .get();
    final teacherId = student.data()?['teacherId'];
    if (teacherId is! String || teacherId.isEmpty) {
      throw const AppFailure('تعذر تحديد مدرسك. كلّم الدعم الفني.');
    }
    return (studentId: studentId, teacherId: teacherId);
  }

  @override
  Future<AttendanceRecord> recordAttendance({
    required String lectureId,
    required String studentName,
    required int grade,
    required String centerName,
  }) async {
    final error = attendanceFormError(
      name: studentName,
      grade: grade,
      centerName: centerName,
    );
    if (error != null) throw AppFailure(error);
    try {
      final context = await _studentContext(lectureId);
      // The app checks the finish line too, so the student gets a clear
      // message instead of a rules refusal. The rules check it again
      // server-side either way.
      final progress = await _firestore
          .collection('students')
          .doc(context.studentId)
          .collection('progress')
          .doc(lectureId)
          .get();
      final watched =
          (progress.data()?['watchedPercent'] as num?)?.toDouble() ?? 0;
      if (!canRecordAttendance(watched)) {
        throw const AppFailure(
          'الحضور بيتسجل بعد ما تشاهد 90٪ من المحاضرة فعليًا. كمّل المشاهدة الأول.',
        );
      }
      final record = AttendanceRecord(
        studentId: context.studentId,
        lectureId: lectureId,
        teacherId: context.teacherId,
        studentName: studentName.trim(),
        grade: grade,
        centerName: centerName.trim(),
      );
      await _firestore.collection('attendance').doc(record.documentId).set({
        'studentId': record.studentId,
        'lectureId': record.lectureId,
        'teacherId': record.teacherId,
        'studentName': record.studentName,
        'grade': record.grade,
        'centerName': record.centerName,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return record;
    } on FirebaseException catch (failure) {
      throw AppFailure(failure.message ?? 'تعذر تسجيل الحضور.');
    }
  }

  @override
  Future<AttendanceRecord?> myAttendance(String lectureId) async {
    try {
      final context = await _studentContext(lectureId);
      final snapshot = await _firestore
          .collection('attendance')
          .doc('${context.studentId}_$lectureId')
          .get();
      if (!snapshot.exists) return null;
      return _fromDoc(snapshot);
    } on FirebaseException catch (failure) {
      throw AppFailure(failure.message ?? 'تعذر تحميل حضورك.');
    }
  }

  @override
  Future<List<AttendanceRecord>> attendanceForLecture(String lectureId) async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول من جديد.');
    try {
      final snapshot = await _firestore
          .collection('attendance')
          .where('teacherId', isEqualTo: user.uid)
          .where('lectureId', isEqualTo: lectureId)
          .get();
      return snapshot.docs.map(_fromDoc).toList(growable: false);
    } on FirebaseException catch (failure) {
      throw AppFailure(failure.message ?? 'تعذر تحميل الحضور.');
    }
  }

  AttendanceRecord _fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const {};
    final createdAt = data['createdAt'];
    return AttendanceRecord(
      studentId: data['studentId'] as String? ?? '',
      lectureId: data['lectureId'] as String? ?? '',
      teacherId: data['teacherId'] as String? ?? '',
      studentName: data['studentName'] as String? ?? '',
      grade: (data['grade'] as num?)?.toInt() ?? 0,
      centerName: data['centerName'] as String? ?? '',
      recordedAt: createdAt is Timestamp ? createdAt.toDate() : null,
    );
  }
}
