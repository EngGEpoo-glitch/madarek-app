import '../../../../shared/models/parent_report.dart';
import '../../domain/repositories/parent_reports_repository.dart';

/// In-memory students for mock mode and widget tests, covering the three cases
/// the report button has to handle: a usable number, a missing one and one that
/// cannot be turned into a link.
class MockParentReportsRepository implements ParentReportsRepository {
  MockParentReportsRepository({List<ParentReportStudent>? students})
    : _students = students ?? _demoStudents;

  final List<ParentReportStudent> _students;

  static const _demoStudents = [
    ParentReportStudent(
      id: 'student-001',
      name: 'سارة أحمد',
      grade: 3,
      parentPhone: '01001234567',
      deviceId: 'mock-device-a',
    ),
    ParentReportStudent(
      id: 'student-002',
      name: 'محمد علي',
      grade: 3,
      parentPhone: '+20 100 765 4321',
      deviceId: 'mock-device-b',
    ),
    ParentReportStudent(
      id: 'student-003',
      name: 'يوسف حسن',
      grade: 3,
      parentPhone: '',
    ),
    ParentReportStudent(
      id: 'student-004',
      name: 'مريم سيد',
      grade: 3,
      parentPhone: '0100',
    ),
  ];

  @override
  Future<ParentReportStudentPage> getTeacherStudents({
    int pageSize = ParentReportsRepository.pageSize,
    String? cursor,
  }) async {
    // The mock keeps the same contract as the real one: pages follow the order
    // the students were given in, and the cursor is the last id handed out.
    final start = cursor == null
        ? 0
        : _students.indexWhere((student) => student.id == cursor) + 1;
    final from = start < 0 ? _students.length : start;
    final slice = _students.skip(from).take(pageSize).toList();
    final hasMore = from + slice.length < _students.length;
    // Same split as the real repository, from the same slice: active for
    // reports/attendance, archived only for the restore list.
    final active = slice.where((student) => !student.isArchived).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final archived = slice.where((student) => student.isArchived).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return ParentReportStudentPage(
      students: active,
      archivedStudents: archived,
      hasMore: hasMore,
      cursor: slice.isEmpty ? cursor : slice.last.id,
    );
  }
}
