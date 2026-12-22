import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/core/providers/lecture_content_provider.dart';
import 'package:madarek/features/exam/data/exam_exit_repository.dart';
import 'package:madarek/features/exam/data/exam_start_repository.dart';
import 'package:madarek/features/exam/data/secure_screen.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_content_repository.dart';
import 'package:madarek/features/lecture/domain/repositories/lecture_content_repository.dart';
import 'package:madarek/features/lecture/presentation/pages/take_quiz_page.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';

/// The quiz the page is opened on: a timed assessment by default, because that
/// is the case the recorded start governs.
class _QuizContent extends MockLectureContentRepository {
  _QuizContent({this.type = QuizType.exam, this.minutes = 10});

  final QuizType type;
  final int minutes;

  @override
  Future<LectureQuiz> getQuiz(String quizId) async => LectureQuiz(
    id: quizId,
    lectureId: 'lecture-1',
    teacherId: 'teacher-1',
    title: 'امتحان الوحدة الأولى',
    type: type,
    timeLimitMinutes: minutes,
    randomizeQuestions: false,
    totalScore: 1,
    questions: const [
      QuizQuestion(
        id: 'q1',
        text: 'ما ناتج ٢ + ٢؟',
        type: QuizQuestionType.multipleChoice,
        options: ['٣', '٤'],
        correctAnswer: '٤',
        points: 1,
      ),
    ],
  );

  @override
  Future<QuizSubmissionResult> submitQuiz({
    required String quizId,
    required Map<String, String> answers,
    String? attemptId,
  }) async => const QuizSubmissionResult(submissionId: 'sub-1', totalScore: 1);
}

/// A start that comes back with no time on it, which is what a swallowed
/// refusal used to look like: the page must not run a clock on it.
class _EmptyStarts implements ExamStartRepository {
  @override
  Future<ExamStart> startOrResume({
    required String quizId,
    required String teacherId,
    int maxAttempts = 1,
  }) async => const ExamStart();
}

/// A start repository that always fails, for the "could not record it" screen.
class _BrokenStarts implements ExamStartRepository {
  @override
  Future<ExamStart> startOrResume({
    required String quizId,
    required String teacherId,
    int maxAttempts = 1,
  }) async => throw StateError('offline');
}

Widget _page({
  required ExamStartRepository starts,
  LectureContentRepository? content,
}) => ProviderScope(
  overrides: [
    lectureContentRepositoryProvider.overrideWithValue(
      content ?? _QuizContent(),
    ),
    examStartRepositoryProvider.overrideWithValue(starts),
    examExitRepositoryProvider.overrideWithValue(InMemoryExamExitRepository()),
    secureScreenProvider.overrideWithValue(const NoopSecureScreen()),
  ],
  child: const MaterialApp(home: TakeQuizPage(quizId: 'quiz-1')),
);

/// Opens the page and lets the quiz and the recorded start load. `pumpAndSettle`
/// cannot be used once the countdown runs: its one-second timer keeps
/// scheduling frames, so the page is pumped by hand instead.
Future<void> _open(WidgetTester tester, Widget page) async {
  await tester.pumpWidget(page);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// The page keeps a one-second timer while it is open, so a test that ends
/// without removing it leaves a pending timer behind.
Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

void main() {
  group('the time left in a recorded start', () {
    final startedAt = DateTime.utc(2026, 12, 12, 9);

    test('counts down from the server start, not from opening the page', () {
      final start = ExamStart(startedAt: startedAt);
      expect(
        start.remainingSeconds(
          timeLimitMinutes: 10,
          now: startedAt.add(const Duration(minutes: 2)),
        ),
        8 * 60,
      );
    });

    test('is zero once the limit has passed', () {
      final start = ExamStart(startedAt: startedAt);
      expect(
        start.remainingSeconds(
          timeLimitMinutes: 10,
          now: startedAt.add(const Duration(minutes: 11)),
        ),
        0,
      );
    });

    test('is the full limit when no start could be read', () {
      const start = ExamStart();
      expect(
        start.remainingSeconds(
          timeLimitMinutes: 15,
          now: DateTime.utc(2026, 12, 12, 9),
        ),
        15 * 60,
      );
    });

    test('an assessment without a limit has no clock at all', () {
      final start = ExamStart(startedAt: startedAt);
      expect(
        start.remainingSeconds(
          timeLimitMinutes: 0,
          now: startedAt.add(const Duration(hours: 3)),
        ),
        isNull,
      );
    });
  });

  testWidgets('an assessment that was handed in cannot be solved again', (
    tester,
  ) async {
    await _open(
      tester,
      _page(
        starts: InMemoryExamStartRepository(
          alreadySubmitted: true,
          startedAt: DateTime.now(),
        ),
      ),
    );

    expect(find.text('سلّمت هذا الاختبار بالفعل'), findsOneWidget);
    expect(find.text('التسليم'), findsNothing);

    await _close(tester);
  });

  testWidgets('a start older than the time limit closes the assessment', (
    tester,
  ) async {
    await _open(
      tester,
      _page(
        starts: InMemoryExamStartRepository(
          startedAt: DateTime.now().subtract(const Duration(minutes: 40)),
        ),
      ),
    );

    expect(find.text('انتهى وقت الاختبار'), findsOneWidget);
    expect(find.text('التسليم'), findsNothing);

    await _close(tester);
  });

  testWidgets('the clock resumes from the recorded start, not from full time', (
    tester,
  ) async {
    await _open(
      tester,
      _page(
        starts: InMemoryExamStartRepository(
          startedAt: DateTime.now().subtract(const Duration(minutes: 2)),
        ),
      ),
    );

    // Ten minutes allowed, two already spent: about eight are left.
    expect(find.textContaining('07:5'), findsOneWidget);
    expect(find.text('التسليم'), findsOneWidget);

    await _close(tester);
  });

  testWidgets('a start that cannot be recorded stops the assessment', (
    tester,
  ) async {
    await _open(tester, _page(starts: _BrokenStarts()));

    expect(find.text('تعذر بدء الاختبار'), findsOneWidget);
    expect(find.text('حاول مرة أخرى'), findsOneWidget);
    expect(find.text('التسليم'), findsNothing);

    await _close(tester);
  });

  testWidgets('an assessment without a time limit never hands itself in', (
    tester,
  ) async {
    await _open(
      tester,
      _page(
        starts: InMemoryExamStartRepository(startedAt: DateTime.now()),
        content: _QuizContent(minutes: 0),
      ),
    );
    await tester.pump(const Duration(seconds: 5));

    expect(find.text('بدون وقت'), findsOneWidget);
    expect(find.text('التسليم'), findsOneWidget);

    await _close(tester);
  });

  testWidgets('a start with no time on it does not open the assessment', (
    tester,
  ) async {
    await _open(tester, _page(starts: _EmptyStarts()));

    expect(find.text('تعذر بدء الاختبار'), findsOneWidget);
    expect(find.text('التسليم'), findsNothing);

    await _close(tester);
  });

  testWidgets('a practice quiz needs no recorded start', (tester) async {
    final starts = InMemoryExamStartRepository(startedAt: DateTime.now());
    await _open(
      tester,
      _page(
        starts: starts,
        content: _QuizContent(type: QuizType.quiz),
      ),
    );

    expect(starts.started, isEmpty);
    expect(find.text('التسليم'), findsOneWidget);

    await _close(tester);
  });
}
