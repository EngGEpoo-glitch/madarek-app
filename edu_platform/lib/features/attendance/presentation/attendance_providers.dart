import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/firestore_attendance_repository.dart';
import '../data/repositories/mock_attendance_repository.dart';
import '../domain/attendance.dart';
import '../domain/repositories/attendance_repository.dart';

final attendanceRepositoryProvider = Provider<AttendanceRepository>((ref) {
  if (Firebase.apps.isEmpty) return MockAttendanceRepository();
  return FirestoreAttendanceRepository(
    firestore: FirebaseFirestore.instance,
    auth: FirebaseAuth.instance,
  );
});

/// The signed-in student's attendance record for a lecture, if recorded.
final myAttendanceProvider = FutureProvider.family<AttendanceRecord?, String>(
  (ref, lectureId) =>
      ref.watch(attendanceRepositoryProvider).myAttendance(lectureId),
);

/// Attendance records for one of the teacher's lectures.
final lectureAttendanceProvider =
    FutureProvider.family<List<AttendanceRecord>, String>(
      (ref, lectureId) => ref
          .watch(attendanceRepositoryProvider)
          .attendanceForLecture(lectureId),
    );
