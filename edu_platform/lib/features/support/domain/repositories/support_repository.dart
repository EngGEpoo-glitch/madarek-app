import '../models/support_report.dart';

/// Files problems for the team and reads the queue back.
abstract class SupportRepository {
  /// Files one report for the signed-in user, with the conversation that led
  /// to it. The student it concerns is taken from the caller's own record, so
  /// a user cannot file a report about somebody else.
  Future<void> fileReport({
    required String summary,
    required List<SupportMessage> transcript,
  });

  /// The reports this account is allowed to see: everything for an
  /// administrator, their own students for a teacher, their own for anyone
  /// else.
  Future<List<SupportReport>> getReports();

  Future<void> setStatus(String reportId, SupportStatus status);
}
