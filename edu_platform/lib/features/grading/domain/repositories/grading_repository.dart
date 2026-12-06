import '../../../../shared/models/grading_submission.dart';

/// The teacher's side of grading: the submissions waiting for them, one
/// submission with the student's answers and the answer key, and the save that
/// turns per-question marks into the grade the student sees.
abstract interface class GradingRepository {
  /// Every submission handed to this teacher, the ones still waiting first and
  /// the newest submission first within each group.
  Future<List<GradingSubmission>> getSubmissionsToGrade();

  /// One submission with its questions, the student's answers and the marks
  /// stored so far.
  Future<GradingSubmission> getSubmission(String submissionId);

  /// Stores the teacher's mark for every question and the total they add up to.
  ///
  /// The total is what the student's results screen shows, so it is computed
  /// here instead of being typed: a teacher who marks every question has already
  /// decided the grade.
  Future<void> saveGrades({
    required String submissionId,
    required Map<String, int> questionScores,
  });
}
