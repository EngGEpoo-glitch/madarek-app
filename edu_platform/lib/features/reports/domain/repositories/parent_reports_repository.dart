import '../../../../shared/models/parent_report.dart';

/// One page of a teacher's students.
///
/// A class can hold hundreds of students, so the list is read a page at a time
/// instead of in one read: [cursor] is where the next page starts, and
/// [hasMore] says whether asking for it would return anything.
class ParentReportStudentPage {
  const ParentReportStudentPage({
    required this.students,
    required this.hasMore,
    this.cursor,
  });

  static const empty = ParentReportStudentPage(students: [], hasMore: false);

  final List<ParentReportStudent> students;
  final bool hasMore;
  final String? cursor;
}

/// The students a teacher can send a report about.
abstract interface class ParentReportsRepository {
  /// How many students one page holds unless a caller asks for another size.
  static const pageSize = 50;

  /// One page of this teacher's active students, sorted by name inside the
  /// page. Pass the [cursor] of the previous page to read the next one.
  Future<ParentReportStudentPage> getTeacherStudents({
    int pageSize,
    String? cursor,
  });
}
