import '../../domain/models/support_report.dart';
import '../../domain/repositories/support_repository.dart';

/// In-memory support reports for tests and the mock flows.
class MockSupportRepository implements SupportRepository {
  MockSupportRepository({
    List<SupportReport>? reports,
    this.studentId,
    this.studentName = 'طالب',
    this.teacherId,
    this.raisedByName = 'طالب',
    this.failWith,
  }) : _reports = [...?reports];

  final List<SupportReport> _reports;
  final String? studentId;
  final String studentName;
  final String? teacherId;
  final String raisedByName;

  /// When set, [fileReport] throws it instead of filing.
  final Object? failWith;

  int filed = 0;

  @override
  Future<void> fileReport({
    required String summary,
    required List<SupportMessage> transcript,
  }) async {
    final failure = failWith;
    if (failure != null) throw failure;
    filed++;
    _reports.insert(
      0,
      SupportReport(
        id: 'report-$filed',
        summary: summary,
        transcript: transcript,
        status: SupportStatus.newReport,
        studentId: studentId,
        studentName: studentName,
        teacherId: teacherId,
        raisedByName: raisedByName,
        createdAt: DateTime(2026, 12, 6, 16, filed),
      ),
    );
  }

  @override
  Future<List<SupportReport>> getReports() async => [..._reports];

  @override
  Future<void> setStatus(String reportId, SupportStatus status) async {
    final index = _reports.indexWhere((report) => report.id == reportId);
    if (index < 0) return;
    final old = _reports[index];
    _reports[index] = SupportReport(
      id: old.id,
      summary: old.summary,
      transcript: old.transcript,
      status: status,
      studentId: old.studentId,
      studentName: old.studentName,
      teacherId: old.teacherId,
      raisedByUid: old.raisedByUid,
      raisedByName: old.raisedByName,
      createdAt: old.createdAt,
    );
  }
}
