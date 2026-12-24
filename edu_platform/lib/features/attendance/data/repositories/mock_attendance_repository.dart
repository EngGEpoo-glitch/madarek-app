import '../../../../core/error/failures.dart';
import '../../domain/attendance.dart';
import '../../domain/repositories/attendance_repository.dart';

/// In-memory attendance for previews and tests. [watchedPercent] stands
/// in for the student's saved progress, so the 90% line can be tested.
class MockAttendanceRepository implements AttendanceRepository {
  MockAttendanceRepository({
    this.watchedPercent = 1,
    List<AttendanceRecord>? records,
  }) : _records = List.of(records ?? const []);

  double watchedPercent;
  final List<AttendanceRecord> _records;

  List<AttendanceRecord> get records => List.unmodifiable(_records);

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
    if (!canRecordAttendance(watchedPercent)) {
      throw const AppFailure(
        'الحضور بيتسجل بعد ما تشاهد 90٪ من المحاضرة فعليًا. كمّل المشاهدة الأول.',
      );
    }
    final record = AttendanceRecord(
      studentId: 'student-001',
      lectureId: lectureId,
      teacherId: 'teacher-001',
      studentName: studentName.trim(),
      grade: grade,
      centerName: centerName.trim(),
      recordedAt: DateTime.now(),
    );
    _records.removeWhere((r) => r.documentId == record.documentId);
    _records.add(record);
    return record;
  }

  @override
  Future<AttendanceRecord?> myAttendance(String lectureId) async {
    for (final record in _records) {
      if (record.lectureId == lectureId && record.studentId == 'student-001') {
        return record;
      }
    }
    return null;
  }

  @override
  Future<List<AttendanceRecord>> attendanceForLecture(String lectureId) async =>
      _records
          .where((record) => record.lectureId == lectureId)
          .toList(growable: false);
}
