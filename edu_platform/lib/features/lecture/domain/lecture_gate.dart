/// The one place the unlock rule lives, so the dashboard, the quiz list and
/// the tests all read the same numbers Yousef set: a quiz opens at 80%
/// watched, and the next lecture needs more than 70% in that quiz.
const double lectureWatchGate = 0.8;

bool quizUnlocked(double watchedPercent) =>
    watchedPercent >= lectureWatchGate;

/// Strictly more than 70%: 7/10 does not open the next lecture, 8/10 does.
bool quizPassedGate({required int? score, required int totalScore}) =>
    score != null && totalScore > 0 && score * 10 > totalScore * 7;

enum NextLectureGate { open, watchPrevious, passPreviousQuiz }

NextLectureGate nextLectureGate({
  required bool isFirst,
  required bool previousHasQuiz,
  required double previousWatchedPercent,
  required bool previousQuizPassed,
}) {
  if (isFirst) return NextLectureGate.open;
  if (previousHasQuiz) {
    return previousQuizPassed
        ? NextLectureGate.open
        : NextLectureGate.passPreviousQuiz;
  }
  return quizUnlocked(previousWatchedPercent)
      ? NextLectureGate.open
      : NextLectureGate.watchPrevious;
}
