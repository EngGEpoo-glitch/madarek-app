/// Attendance for one lecture, as Yousef set it: after finishing the
/// lecture 100%, the student writes their name, grade and center name,
/// and that records them present (حاضر). Before 100% there is no form
/// and nothing to record — the rules enforce the same line server-side.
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

  /// The three things the student writes in the form.
  final String studentName;
  final int grade;
  final String centerName;
  final DateTime? recordedAt;

  /// One document per student per lecture, so re-submitting corrects the
  /// same record instead of counting the student twice.
  String get documentId => '${studentId}_$lectureId';
}

/// The finish line for attendance. 99% rather than a literal 1.0 because
/// playback positions are whole seconds: a student who watched to the
/// last second of a long video can land a fraction under 100%.
const double attendanceWatchGate = 0.99;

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
