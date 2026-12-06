import '../../../../shared/models/lecture_quiz.dart';
import '../../../../shared/models/xp_award.dart';

/// XP a student earns for finishing lectures and handing in assessments.
abstract interface class XpRepository {
  Future<XpSummary> getStudentXp();

  /// Awards the lecture-completion points for [lectureId].
  ///
  /// Returns the new award, or null when this lecture was already awarded. A
  /// repeat call is not an error: the award is keyed by the lecture, so it can
  /// only ever be counted once.
  Future<XpAward?> awardForLecture(String lectureId);

  /// Awards the points for handing in [submissionId] of [quizType].
  ///
  /// Returns null when this submission was already awarded.
  Future<XpAward?> awardForQuiz({
    required String quizId,
    required QuizType quizType,
    required String submissionId,
  });
}
