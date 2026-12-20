import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/core/providers/lecture_content_provider.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/features/exam/data/exam_exit_repository.dart';
import 'package:madarek/features/exam/data/exam_start_repository.dart';
import 'package:madarek/features/exam/data/secure_screen.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_content_repository.dart';
import 'package:madarek/features/lecture/domain/repositories/lecture_content_repository.dart';
import 'package:madarek/features/lecture/presentation/pages/take_quiz_page.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';

class _QuizRepository extends MockLectureContentRepository {
  _QuizRepository({required this.timeLimitMinutes});

  final int timeLimitMinutes;
  int submissions = 0;
  Map<String, String>? sentAnswers;

  @override
  Future<LectureQuiz> getQuiz(String quizId) async => LectureQuiz(
    id: quizId,
    lectureId: 'lecture-1',
    teacherId: 'teacher-1',
    title: 'كويز الدرس الأول',
    type: QuizType.quiz,
    timeLimitMinutes: timeLimitMinutes,
    randomizeQuestions: false,
    totalScore: 2,
    questions: const [
      QuizQuestion(
        id: 'q1',
        text: 'ما ناتج ٢ + ٢؟',
        type: QuizQuestionType.multipleChoice,
        options: ['٣', '٤'],
        correctAnswer: '٤',
        points: 1,
      ),
      QuizQuestion(
        id: 'q2',
        text: 'ما ناتج ٣ + ٣؟',
        type: QuizQuestionType.multipleChoice,
        options: ['٥', '٦'],
        correctAnswer: '٦',
        points: 1,
      ),
    ],
  );

  @override
  Future<QuizSubmissionResult> submitQuiz({
    required String quizId,
    required Map<String, String> answers,
    String? attemptId,
  }) async {
    submissions++;
    sentAnswers = Map.of(answers);
    return const QuizSubmissionResult(
      submissionId: 'submission-1',
      score: 1,
      totalScore: 2,
    );
  }
}

Widget _page(LectureContentRepository content, ThemeData theme) =>
    ProviderScope(
      overrides: [
        lectureContentRepositoryProvider.overrideWithValue(content),
        examStartRepositoryProvider.overrideWithValue(
          InMemoryExamStartRepository(startedAt: DateTime.now()),
        ),
        examExitRepositoryProvider.overrideWithValue(
          InMemoryExamExitRepository(),
        ),
        secureScreenProvider.overrideWithValue(const NoopSecureScreen()),
      ],
      child: MaterialApp(
        theme: theme,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const TakeQuizPage(quizId: 'quiz-1'),
      ),
    );

Future<void> _open(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(page);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// Goldens must draw with the app's Cairo font and real icons, not the test
/// font, or Arabic text measures wider than it does on a phone.
Future<void> _loadCairo() async {
  final loader = FontLoader('Cairo');
  for (final weight in [
    'Cairo-Regular',
    'Cairo-SemiBold',
    'Cairo-Bold',
    'Cairo-ExtraBold',
    'Cairo-Black',
  ]) {
    loader.addFont(rootBundle.load('assets/fonts/$weight.ttf'));
  }
  await loader.load();
  final icons = File(
    '${Platform.environment['FLUTTER_ROOT'] ?? '/tmp/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons')
      ..addFont(Future.value(icons.readAsBytesSync().buffer.asByteData()));
    await iconLoader.load();
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadCairo();
  });
  for (final (name, theme, tokens) in [
    ('light', BorhanTheme.light, BorhanColors.light),
    ('dark', BorhanTheme.dark, BorhanColors.dark),
  ]) {
    testWidgets('calm prominent timer and submit button in $name mode', (
      tester,
    ) async {
      final content = _QuizRepository(timeLimitMinutes: 10);
      await _open(tester, _page(content, theme));

      // The teacher-set duration, shown big with a full progress bar, in the
      // theme blue — not red while there is plenty of time.
      expect(find.byKey(const Key('quiz-timer')), findsOneWidget);
      expect(find.text('الوقت المتبقي'), findsOneWidget);
      expect(find.text('10:00'), findsOneWidget);
      final bar = tester.widget<LinearProgressIndicator>(
        find.byKey(const Key('quiz-timer-bar')),
      );
      expect(bar.value, 1.0);
      expect(bar.valueColor?.value, tokens.blue);
      final label = tester.widget<Text>(
        find.byKey(const Key('quiz-timer-label')),
      );
      expect(label.style?.color, tokens.ink);
      expect(find.text('التسليم'), findsOneWidget);

      await expectLater(
        find.byType(TakeQuizPage),
        matchesGoldenFile('goldens/quiz_timer_$name.png'),
      );

      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('the timer turns red in the last minute', (tester) async {
    final content = _QuizRepository(timeLimitMinutes: 1);
    await _open(tester, _page(content, BorhanTheme.dark));

    expect(find.text('01:00'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byKey(const Key('quiz-timer-bar')),
    );
    expect(bar.valueColor?.value, BorhanColors.dark.danger);
    final label = tester.widget<Text>(
      find.byKey(const Key('quiz-timer-label')),
    );
    expect(label.style?.color, BorhanColors.dark.danger);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('confirming shows answered and left, cancel keeps solving', (
    tester,
  ) async {
    final content = _QuizRepository(timeLimitMinutes: 10);
    await _open(tester, _page(content, BorhanTheme.light));

    await tester.tap(find.text('٤'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('submit-quiz')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('جاوبت على 1 من 2 سؤال.'), findsOneWidget);
    expect(find.textContaining('لسه فاضل 1 سؤال'), findsOneWidget);
    expect(content.submissions, 0);

    await tester.tap(find.byKey(const Key('cancel-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(content.submissions, 0);
    expect(find.byKey(const Key('submit-quiz')), findsOneWidget);

    // Confirming the second time hands the answers in.
    await tester.tap(find.byKey(const Key('submit-quiz')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.byKey(const Key('confirm-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(content.submissions, 1);
    expect(content.sentAnswers, {'q1': '٤'});

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('all answered says so in the confirmation', (tester) async {
    final content = _QuizRepository(timeLimitMinutes: 10);
    await _open(tester, _page(content, BorhanTheme.light));

    await tester.tap(find.text('٤'));
    await tester.pump();
    await tester.tap(find.text('٦'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('submit-quiz')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('جاوبت على 2 من 2 سؤال.'), findsOneWidget);
    expect(find.text('جاوبت على كل الأسئلة.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('cancel-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('time up still hands in automatically, no confirmation', (
    tester,
  ) async {
    final content = _QuizRepository(timeLimitMinutes: 1);
    await _open(tester, _page(content, BorhanTheme.light));

    await tester.tap(find.text('٤'));
    await tester.pump();
    // Run the teacher-set minute out.
    await tester.pump(const Duration(seconds: 61));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byKey(const Key('confirm-submit')), findsNothing);
    expect(content.submissions, 1);
    expect(content.sentAnswers, {'q1': '٤'});

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
