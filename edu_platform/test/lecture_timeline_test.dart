// The student lecture timeline (design #2): steps in Yousef's order, each
// locked / current / done by his gate rules — quiz at 80% watched, next
// lecture past 70% in the quiz, or 80% watched with no quiz.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/features/lecture/domain/lecture_timeline.dart';
import 'package:madarek/features/lecture/presentation/widgets/lecture_timeline.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';
import 'package:madarek/shared/models/quiz_result.dart';

LectureQuiz _quiz(QuizType type) => LectureQuiz(
  id: 'q-${type.name}',
  lectureId: 'lecture-1',
  teacherId: 'teacher-1',
  title: type.label,
  type: type,
  timeLimitMinutes: 10,
  randomizeQuestions: false,
  totalScore: 10,
);

QuizResult _result(QuizType type, int? score) => QuizResult(
  id: 'r-${type.name}',
  quizId: 'q-${type.name}',
  lectureId: 'lecture-1',
  quizTitle: type.label,
  type: type,
  totalScore: 10,
  score: score,
);

List<LectureTimelineStep> _steps({
  double watched = 0,
  bool completed = false,
  List<LectureQuiz> quizzes = const [],
  List<QuizResult> results = const [],
  bool gatePassed = false,
  int files = 0,
  bool next = true,
  bool hasVideo = true,
}) => lectureTimelineSteps(
  hasVideo: hasVideo,
  watchedPercent: watched,
  videoCompleted: completed,
  quizzes: quizzes,
  results: results,
  quizGatePassed: gatePassed,
  fileCount: files,
  hasNextLecture: next,
);

LectureTimelineStep _step(
  List<LectureTimelineStep> steps,
  LectureStepKind kind,
) => steps.singleWhere((s) => s.kind == kind);

void main() {
  group('lecture timeline states', () {
    test('steps come in the approved order and absent steps are hidden', () {
      final steps = _steps(
        quizzes: [_quiz(QuizType.quiz), _quiz(QuizType.exam)],
        files: 2,
      );
      expect(steps.map((s) => s.kind), [
        LectureStepKind.video,
        LectureStepKind.quiz,
        LectureStepKind.exam,
        LectureStepKind.files,
        LectureStepKind.nextLecture,
      ]);

      final bare = _steps(next: false);
      expect(bare.map((s) => s.kind), [LectureStepKind.video]);
    });

    test('quiz and exam stay locked before 80% watched, with the reason', () {
      final steps = _steps(
        watched: 0.62,
        quizzes: [_quiz(QuizType.quiz), _quiz(QuizType.exam)],
      );
      expect(
        _step(steps, LectureStepKind.video).state,
        LectureStepState.current,
      );
      expect(
        _step(steps, LectureStepKind.video).subtitle,
        contains('فاضل 18٪'),
      );
      final quiz = _step(steps, LectureStepKind.quiz);
      expect(quiz.state, LectureStepState.locked);
      expect(quiz.subtitle, contains('80٪'));
      expect(_step(steps, LectureStepKind.exam).state, LectureStepState.locked);
      expect(
        _step(steps, LectureStepKind.nextLecture).state,
        LectureStepState.locked,
      );
    });

    test('at 80% the video is done and the quiz becomes current', () {
      final steps = _steps(watched: 0.8, quizzes: [_quiz(QuizType.quiz)]);
      expect(_step(steps, LectureStepKind.video).state, LectureStepState.done);
      expect(
        _step(steps, LectureStepKind.quiz).state,
        LectureStepState.current,
      );
      // Next lecture still waits for more than 70% in the quiz.
      final next = _step(steps, LectureStepKind.nextLecture);
      expect(next.state, LectureStepState.locked);
      expect(next.subtitle, contains('70٪'));
    });

    test('exactly 70% does not open the next lecture, above 70% does', () {
      final at70 = _steps(
        watched: 1,
        completed: true,
        quizzes: [_quiz(QuizType.quiz)],
        results: [_result(QuizType.quiz, 7)],
      );
      expect(_step(at70, LectureStepKind.quiz).state, LectureStepState.current);
      expect(
        _step(at70, LectureStepKind.nextLecture).state,
        LectureStepState.locked,
      );

      final above70 = _steps(
        watched: 1,
        completed: true,
        quizzes: [_quiz(QuizType.quiz)],
        results: [_result(QuizType.quiz, 8)],
      );
      expect(_step(above70, LectureStepKind.quiz).state, LectureStepState.done);
      expect(
        _step(above70, LectureStepKind.nextLecture).state,
        LectureStepState.available,
      );
    });

    test('with no quiz the next lecture opens at 80% watched', () {
      final before = _steps(watched: 0.5);
      expect(
        _step(before, LectureStepKind.nextLecture).state,
        LectureStepState.locked,
      );
      expect(
        _step(before, LectureStepKind.nextLecture).subtitle,
        contains('80٪'),
      );

      final after = _steps(watched: 0.85);
      expect(
        _step(after, LectureStepKind.nextLecture).state,
        LectureStepState.available,
      );
    });

    test('files are available, never a gate', () {
      final steps = _steps(files: 1);
      expect(
        _step(steps, LectureStepKind.files).state,
        LectureStepState.available,
      );
    });

    test('a submitted exam is done even before the teacher grades it', () {
      final steps = _steps(
        watched: 0.9,
        quizzes: [_quiz(QuizType.exam)],
        results: [_result(QuizType.exam, null)],
      );
      expect(_step(steps, LectureStepKind.exam).state, LectureStepState.done);
    });
  });

  group('lecture timeline widget', () {
    for (final dark in [false, true]) {
      testWidgets('renders states in ${dark ? 'dark' : 'light'} mode', (
        tester,
      ) async {
        final steps = _steps(
          watched: 0.62,
          quizzes: [_quiz(QuizType.quiz), _quiz(QuizType.exam)],
          files: 2,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? BorhanTheme.dark : BorhanTheme.light,
            home: Scaffold(
              body: SingleChildScrollView(
                child: LectureTimeline(steps: steps, child: (_) => null),
              ),
            ),
          ),
        );
        expect(find.text('مشاهدة الفيديو'), findsOneWidget);
        expect(find.text('كويز سريع'), findsOneWidget);
        expect(find.text('امتحان المحاضرة'), findsOneWidget);
        expect(find.text('ملخص وملفات'), findsOneWidget);
        expect(find.text('المحاضرة الجاية'), findsOneWidget);
        expect(find.text('دورك'), findsOneWidget);
        expect(find.text('مقفولة'), findsWidgets);
        expect(find.text('متاحة'), findsOneWidget);
        expect(find.byIcon(Icons.lock_rounded), findsWidgets);
      });
    }
  });
}
