import '../../../../shared/models/parent_report.dart';

/// The students a teacher can send a report about.
abstract interface class ParentReportsRepository {
  /// Every active student of this teacher, by name.
  Future<List<ParentReportStudent>> getTeacherStudents();
}
