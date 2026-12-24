/// Attendance for one lecture, as Yousef set it: after really watching
/// 90% of the lecture (the practical 100% — played stretches, not the
/// furthest position), the student confirms the form — name and grade
/// filled from their app data, only the center typed — and that records
/// them present (حاضر). Before 90% there is no form and nothing to
/// record — the rules enforce the same line server-side.
class AttendanceRecord {
  const AttendanceRecord({
    required this.studentId,
    required this.lectureId,
    required this.teacherId,
    required this.studentName,
    required this.grade,
    required this.centerName,
    this.recordedAt,
  });

  final String studentId;
  final String lectureId;
  final String teacherId;

  /// Name and grade come from the student's app data; the center is the
  /// one thing the student writes in the form.
  final String studentName;
  final int grade;
  final String centerName;
  final DateTime? recordedAt;

  /// One document per student per lecture, so re-submitting corrects the
  /// same record instead of counting the student twice.
  String get documentId => '${studentId}_$lectureId';
}

/// The finish line for attendance: 90% really watched, Yousef's practical
/// 100% (2026-12-24), replacing the earlier 99% of furthest position.
const double attendanceWatchGate = 0.90;

bool canRecordAttendance(double watchedPercent) =>
    watchedPercent >= attendanceWatchGate;

/// Validates the form's three fields; returns an Arabic message for the
/// student, or null when the form can be sent.
String? attendanceFormError({
  required String name,
  required int? grade,
  required String centerName,
}) {
  if (name.trim().length < 3) return 'اكتب اسمك كامل.';
  if (grade == null || grade < 1 || grade > 12) return 'اختر الصف الدراسي.';
  if (centerName.trim().length < 2) return 'اكتب اسم السنتر.';
  return null;
}

/// حضر / لسه for one student in the teacher's list.
enum AttendanceState { present, notYet }

AttendanceState attendanceStateFor(
  String studentId,
  List<AttendanceRecord> records,
) => records.any((record) => record.studentId == studentId)
    ? AttendanceState.present
    : AttendanceState.notYet;
