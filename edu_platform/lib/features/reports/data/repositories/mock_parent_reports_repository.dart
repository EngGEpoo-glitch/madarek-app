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
    ),
    ParentReportStudent(
      id: 'student-002',
      name: 'محمد علي',
      grade: 3,
      parentPhone: '+20 100 765 4321',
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
  Future<List<ParentReportStudent>> getTeacherStudents() async => _students;
}
