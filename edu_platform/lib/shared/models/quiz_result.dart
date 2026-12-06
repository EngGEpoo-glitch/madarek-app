import 'lecture_quiz.dart';

/// One assessment a student has handed in, kept so the score survives closing
/// the result dialog, leaving the app or signing in again.
///
/// Practice quizzes are graded on the device, so [score] is set as soon as the
/// answers are submitted. Exams and homework are graded by the teacher, so
/// [score] stays null until the teacher grades them.
class QuizResult {
  const QuizResult({
    required this.id,
    required this.quizId,
    required this.lectureId,
    required this.quizTitle,
    required this.type,
    required this.totalScore,
    this.score,
    this.submittedAt,
  });

  final String id;
  final String quizId;
  final String lectureId;
  final String quizTitle;
  final QuizType type;
  final int totalScore;
  final int? score;
  final DateTime? submittedAt;

  bool get isGraded => score != null;

  /// The score as a fraction of the full mark, or null while it is ungraded.
  double? get ratio {
    final value = score;
    if (value == null || totalScore <= 0) return null;
    return value / totalScore;
  }
}
