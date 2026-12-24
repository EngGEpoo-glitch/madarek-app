import '../attendance.dart';

abstract interface class AttendanceRepository {
  /// Records the signed-in student present for [lectureId] with the
  /// form's three fields. Refused below 90% really watched — by the app and,
  /// independently, by the Firestore rules.
  Future<AttendanceRecord> recordAttendance({
    required String lectureId,
    required String studentName,
    required int grade,
    required String centerName,
  });

  /// The signed-in student's own record for a lecture, if they already
  /// recorded attendance.
  Future<AttendanceRecord?> myAttendance(String lectureId);

  /// Every attendance record for one of the teacher's lectures.
  Future<List<AttendanceRecord>> attendanceForLecture(String lectureId);
}
