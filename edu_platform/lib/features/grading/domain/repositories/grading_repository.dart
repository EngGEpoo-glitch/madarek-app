import '../../../../shared/models/grading_submission.dart';

/// The teacher's side of grading: the submissions waiting for them, one
/// submission with the student's answers and the answer key, and the save that
/// turns per-question marks into the grade the student sees.
/// One page of the teacher's grading queue.
class GradingQueuePage {
  const GradingQueuePage({
    required this.submissions,
    required this.hasMore,
    this.cursor,
  });

  final List<GradingSubmission> submissions;
  final bool hasMore;
  final String? cursor;
}

abstract interface class GradingRepository {
  /// How many submissions one page holds unless a caller asks for another size.
  static const pageSize = 50;

  /// One page of the submissions handed to this teacher. A teacher with years
  /// of hand-ins behind them should not wait for all of them to open the queue.
  Future<GradingQueuePage> getSubmissionsToGrade({
    int pageSize,
    String? cursor,
  });

  /// Every submission one student handed in, newest first.
  ///
  /// The parent report needs one student's results, not the whole queue, so it
  /// reads them here instead of filtering the queue the teacher grades from.
  Future<List<GradingSubmission>> getStudentSubmissions(String studentId);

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
