import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/features/lecture/domain/lecture_gate.dart';

void main() {
  test('quiz opens at exactly 80% watched, not before', () {
    expect(quizUnlocked(0.79), isFalse);
    expect(quizUnlocked(0.8), isTrue);
    expect(quizUnlocked(1), isTrue);
  });

  test('next lecture needs more than 70% in the quiz', () {
    expect(quizPassedGate(score: 7, totalScore: 10), isFalse);
    expect(quizPassedGate(score: 8, totalScore: 10), isTrue);
    expect(quizPassedGate(score: null, totalScore: 10), isFalse);
    expect(quizPassedGate(score: 70, totalScore: 100), isFalse);
    expect(quizPassedGate(score: 71, totalScore: 100), isTrue);
  });

  test('quiz outranks video; without quiz the video gates', () {
    expect(
      nextLectureGate(
        isFirst: false,
        previousHasQuiz: true,
        previousWatchedPercent: 1,
        previousQuizPassed: false,
      ),
      NextLectureGate.passPreviousQuiz,
    );
    expect(
      nextLectureGate(
        isFirst: false,
        previousHasQuiz: true,
        previousWatchedPercent: 0.8,
        previousQuizPassed: true,
      ),
      NextLectureGate.open,
    );
    expect(
      nextLectureGate(
        isFirst: false,
        previousHasQuiz: false,
        previousWatchedPercent: 0.79,
        previousQuizPassed: false,
      ),
      NextLectureGate.watchPrevious,
    );
    expect(
      nextLectureGate(
        isFirst: false,
        previousHasQuiz: false,
        previousWatchedPercent: 0.8,
        previousQuizPassed: false,
      ),
      NextLectureGate.open,
    );
    expect(
      nextLectureGate(
        isFirst: true,
        previousHasQuiz: true,
        previousWatchedPercent: 0,
        previousQuizPassed: false,
      ),
      NextLectureGate.open,
    );
  });
}
