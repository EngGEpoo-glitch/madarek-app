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
import 'package:madarek/features/lecture/presentation/pages/create_quiz_page.dart';
import 'package:madarek/features/lecture/presentation/pages/take_quiz_page.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';

/// A quiz of one type, with the settings that type carries.
class _TypedRepository extends MockLectureContentRepository {
  _TypedRepository(this.quiz);

  final LectureQuiz quiz;
  Map<String, String>? sentAnswers;
  int submissions = 0;

  @override
  Future<LectureQuiz> getQuiz(String quizId) async => quiz;

  @override
  Future<QuizSubmissionResult> submitQuiz({
    required String quizId,
    required Map<String, String> answers,
    String? attemptId,
  }) async {
    submissions++;
    sentAnswers = Map.of(answers);
    final score = quiz.type == QuizType.quiz
        ? quiz.questions
              .where((q) => answers[q.id] == q.correctAnswer)
              .fold<int>(0, (sum, q) => sum + q.points)
        : null;
    return QuizSubmissionResult(
      submissionId: 'submission-1',
      score: score,
      totalScore: quiz.totalScore,
    );
  }
}

const _questions = [
  QuizQuestion(
    id: 'q1',
    text: 'ما ناتج 7 × 8 ؟',
    type: QuizQuestionType.multipleChoice,
    options: ['54', '56', '63', '48'],
    correctAnswer: '56',
    points: 10,
    hint: '7 × 4 = 28، ضاعفها تبقى كام؟',
  ),
  QuizQuestion(
    id: 'q2',
    text: 'ما ناتج 6 × 6 ؟',
    type: QuizQuestionType.multipleChoice,
    options: ['30', '36'],
    correctAnswer: '36',
    points: 10,
  ),
];

LectureQuiz _quiz(QuizType type) => LectureQuiz(
  id: 'quiz-1',
  lectureId: 'lecture-1',
  teacherId: 'teacher-1',
  title: switch (type) {
    QuizType.quiz => 'كويز جدول الضرب',
    QuizType.homework => 'واجب جدول الضرب',
    QuizType.exam => 'امتحان الشهر — رياضيات',
  },
  type: type,
  timeLimitMinutes: 20,
  randomizeQuestions: false,
  totalScore: 20,
  questions: _questions,
  perQuestionSeconds: type == QuizType.quiz ? 20 : null,
  dueAt: type == QuizType.homework
      ? DateTime(2027, 1, 7, 21)
      : null,
  maxAttempts: type == QuizType.homework ? 3 : null,
  preventBack: type == QuizType.exam ? true : null,
);

Widget _page(
  _TypedRepository content, {
  ThemeData? theme,
  ExamStartRepository? starts,
  Widget? home,
}) => ProviderScope(
  overrides: [
    lectureContentRepositoryProvider.overrideWithValue(content),
    examStartRepositoryProvider.overrideWithValue(
      starts ?? InMemoryExamStartRepository(startedAt: DateTime.now()),
    ),
    examExitRepositoryProvider.overrideWithValue(InMemoryExamExitRepository()),
    secureScreenProvider.overrideWithValue(const NoopSecureScreen()),
  ],
  child: MaterialApp(
    theme: theme ?? BorhanTheme.light,
    debugShowCheckedModeBanner: false,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: home ?? const TakeQuizPage(quizId: 'quiz-1'),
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

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

/// Goldens must draw with the app's Cairo font and real icons.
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

  group('the type fields and old documents', () {
    test('a hint rides in the public question, the answer key does not', () {
      const question = QuizQuestion(
        id: 'q1',
        text: 'سؤال',
        type: QuizQuestionType.multipleChoice,
        options: ['أ', 'ب'],
        correctAnswer: 'ب',
        points: 1,
        hint: 'فكّر في الجمع المتكرر',
      );
      final public = question.toPublicJson();
      expect(public['hint'], 'فكّر في الجمع المتكرر');
      expect(public.containsKey('correctAnswer'), isFalse);
      expect(QuizQuestion.fromJson(public).hint, 'فكّر في الجمع المتكرر');
    });

    test('a question written before hints existed parses without one', () {
      final question = QuizQuestion.fromJson({
        'id': 'q1',
        'text': 'سؤال',
        'type': 'multipleChoice',
        'options': ['أ', 'ب'],
        'points': 1,
      });
      expect(question.hint, isNull);
      expect(question.hasHint, isFalse);
    });

    test('missing fields keep the old behaviour', () {
      LectureQuiz old(QuizType type) => LectureQuiz(
        id: 'q',
        lectureId: 'l',
        teacherId: 't',
        title: 'قديم',
        type: type,
        timeLimitMinutes: 20,
        randomizeQuestions: false,
        totalScore: 1,
      );
      // Old homework: one hand-in, as its students were promised.
      expect(old(QuizType.homework).effectiveMaxAttempts, 1);
      // Old quiz: whole-quiz clock, no per-question timer.
      expect(old(QuizType.quiz).perQuestion, isFalse);
      // Old exam: no going back, which is what an exam is.
      expect(old(QuizType.exam).noBack, isTrue);
      expect(old(QuizType.exam).effectiveMaxAttempts, 1);
    });
  });

  testWidgets('quiz: one question, its own clock, result at once', (
    tester,
  ) async {
    final content = _TypedRepository(_quiz(QuizType.quiz));
    await _open(
      tester,
      _page(
        content,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const Key('open-quiz'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const TakeQuizPage(quizId: 'quiz-1'),
                  ),
                ),
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open-quiz')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('assessment-header-quiz')), findsOneWidget);
    expect(find.text('وقت السؤال'), findsOneWidget);
    expect(find.text('00:20'), findsOneWidget);
    // One question at a time: the second is not on screen.
    expect(find.textContaining('7 × 8'), findsOneWidget);
    expect(find.textContaining('6 × 6'), findsNothing);
    // No moving on before answering.
    final next = tester.widget<FilledButton>(
      find.byKey(const Key('next-question')),
    );
    expect(next.onPressed, isNull);

    await tester.tap(find.text('54'));
    await tester.pump();
    expect(find.byKey(const Key('quiz-feedback-q1')), findsOneWidget);
    expect(find.textContaining('غلط، الإجابة الصح: 56'), findsOneWidget);

    await tester.tap(find.byKey(const Key('next-question')));
    await tester.pump();
    expect(find.textContaining('6 × 6'), findsOneWidget);
    expect(find.textContaining('7 × 8'), findsNothing);

    await tester.tap(find.text('36'));
    await tester.pump();
    expect(find.textContaining('صح! +10 نقط'), findsOneWidget);

    await tester.tap(find.byKey(const Key('submit-quiz')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // Confirmation first: no hand-in until the student agrees, and the
    // dialog says the answers cannot be edited afterwards.
    expect(content.submissions, 0);
    expect(
      find.textContaining('مش هتقدر تعدّل إجاباتك بعد التسليم'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('confirm-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(content.submissions, 1);
    expect(content.sentAnswers, {'q1': '54', 'q2': '36'});
    expect(find.textContaining('درجتك: 10 من 20'), findsOneWidget);
    await tester.tap(find.text('حسنًا'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // After the result, the page exits on its own — back to where the
    // student came from, no back-arrow hunt.
    expect(find.byKey(const Key('open-quiz')), findsOneWidget);
    expect(content.submissions, 1);
    await _close(tester);
  });

  testWidgets('quiz: a question whose time runs out locks as timed out', (
    tester,
  ) async {
    final quiz = LectureQuiz(
      id: 'quiz-1',
      lectureId: 'lecture-1',
      teacherId: 'teacher-1',
      title: 'كويز سريع',
      type: QuizType.quiz,
      timeLimitMinutes: 1,
      randomizeQuestions: false,
      totalScore: 20,
      questions: _questions,
      perQuestionSeconds: 5,
    );
    await _open(tester, _page(_TypedRepository(quiz)));
    await tester.pump(const Duration(seconds: 6));
    expect(find.textContaining('الوقت خلص!'), findsOneWidget);
    final next = tester.widget<FilledButton>(
      find.byKey(const Key('next-question')),
    );
    expect(next.onPressed, isNotNull);
    await _close(tester);
  });

  testWidgets('homework: notebook, deadline, attempts, hint, retry', (
    tester,
  ) async {
    final content = _TypedRepository(_quiz(QuizType.homework));
    await _open(
      tester,
      _page(
        content,
        starts: InMemoryExamStartRepository(
          startedAt: DateTime.now(),
          attemptsUsed: 1,
          previousAnswers: const {'q1': '54'},
        ),
      ),
    );

    expect(find.byKey(const Key('assessment-header-homework')), findsOneWidget);
    expect(find.byKey(const Key('homework-due')), findsOneWidget);
    expect(find.textContaining('المحاولة 2 من 3'), findsWidgets);
    // Both questions are on the page: homework can be reviewed and edited.
    expect(find.textContaining('7 × 8'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('6 × 6'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('6 × 6'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('hint-button-q1')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );

    await tester.tap(find.byKey(const Key('hint-button-q1')));
    await tester.pump();
    expect(find.byKey(const Key('hint-box-q1')), findsOneWidget);
    expect(find.textContaining('ضاعفها'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('submit-quiz')));
    await tester.tap(find.byKey(const Key('submit-quiz')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('دي المحاولة 2 من 3'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(content.submissions, 1);
    // The previous hand-in's answer rode along, ready to be edited.
    expect(content.sentAnswers?['q1'], '54');
    expect(find.textContaining('تقدر تفتح الواجب وتعدّل'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('homework: spent attempts close the page', (tester) async {
    await _open(
      tester,
      _page(
        _TypedRepository(_quiz(QuizType.homework)),
        starts: InMemoryExamStartRepository(
          startedAt: DateTime.now(),
          attemptsUsed: 3,
        ),
      ),
    );
    expect(find.text('سلّمت هذا الاختبار بالفعل'), findsOneWidget);
    expect(find.textContaining('خلصت محاولات تسليم الواجب'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('homework: a passed deadline closes the page', (tester) async {
    final quiz = LectureQuiz(
      id: 'quiz-1',
      lectureId: 'lecture-1',
      teacherId: 'teacher-1',
      title: 'واجب فات معاده',
      type: QuizType.homework,
      timeLimitMinutes: 20,
      randomizeQuestions: false,
      totalScore: 20,
      questions: _questions,
      dueAt: DateTime.now().subtract(const Duration(hours: 1)),
      maxAttempts: 3,
    );
    await _open(tester, _page(_TypedRepository(quiz)));
    expect(find.text('عدّى معاد تسليم الواجب'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('exam: navy frame, stamp, one question, no going back', (
    tester,
  ) async {
    final content = _TypedRepository(_quiz(QuizType.exam));
    await _open(tester, _page(content));

    expect(find.byKey(const Key('assessment-header-exam')), findsOneWidget);
    expect(find.byKey(const Key('exam-stamp')), findsWidgets);
    expect(find.textContaining('7 × 8'), findsOneWidget);
    expect(find.textContaining('6 × 6'), findsNothing);
    expect(find.textContaining('مش هتقدر ترجع للسؤال ده'), findsOneWidget);
    // No answer yet: التالي waits, skipping is a deliberate choice.
    final next = tester.widget<FilledButton>(
      find.byKey(const Key('next-question')),
    );
    expect(next.onPressed, isNull);
    expect(find.byKey(const Key('skip-question')), findsOneWidget);

    await tester.tap(find.text('56'));
    await tester.pump();
    // No correctness is revealed in an exam.
    expect(find.byKey(const Key('quiz-feedback-q1')), findsNothing);

    await tester.tap(find.byKey(const Key('next-question')));
    await tester.pump();
    expect(find.textContaining('6 × 6'), findsOneWidget);
    expect(find.textContaining('7 × 8'), findsNothing);

    await tester.tap(find.text('36'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('submit-quiz')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('جاوبت على 2 من 2 سؤال.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(content.sentAnswers, {'q1': '56', 'q2': '36'});
    await _close(tester);
  });

  testWidgets('exam with going back allowed keeps the question list', (
    tester,
  ) async {
    final quiz = LectureQuiz(
      id: 'quiz-1',
      lectureId: 'lecture-1',
      teacherId: 'teacher-1',
      title: 'امتحان مفتوح الرجوع',
      type: QuizType.exam,
      timeLimitMinutes: 20,
      randomizeQuestions: false,
      totalScore: 20,
      questions: _questions,
      preventBack: false,
    );
    await _open(tester, _page(_TypedRepository(quiz)));
    expect(find.textContaining('7 × 8'), findsOneWidget);
    expect(find.textContaining('6 × 6'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('teacher picks the type by its shape and gets its fields', (
    tester,
  ) async {
    final content = _TypedRepository(_quiz(QuizType.quiz));
    await _open(
      tester,
      _page(content, home: const CreateQuizPage(lectureId: 'lecture-1')),
    );
    // A tall viewport, so the whole form is built and tappable without
    // fighting the list's lazy building.
    tester.view.physicalSize = const Size(1080, 7200);
    await tester.pump();
    expect(find.byKey(const Key('assessment-type-quiz')), findsOneWidget);
    expect(find.byKey(const Key('assessment-type-homework')), findsOneWidget);
    expect(find.byKey(const Key('assessment-type-exam')), findsOneWidget);
    // Quiz is the default: seconds per question, no deadline fields.
    await tester.scrollUntilVisible(
      find.byKey(const Key('quiz-per-question-seconds')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('quiz-per-question-seconds')), findsOneWidget);
    expect(find.byKey(const Key('homework-due-at')), findsNothing);

    await tester.scrollUntilVisible(
      find.byKey(const Key('assessment-type-homework')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('assessment-type-homework')));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const Key('homework-max-attempts')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('homework-due-at')), findsOneWidget);
    expect(find.byKey(const Key('homework-max-attempts')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('question-hint-0')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('question-hint-0')), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('assessment-type-exam')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('assessment-type-exam')));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const Key('exam-prevent-back')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('exam-prevent-back')), findsOneWidget);
    expect(find.byKey(const Key('question-hint-0')), findsNothing);
    await _close(tester);
  });

  for (final (name, theme) in [
    ('light', BorhanTheme.light),
    ('dark', BorhanTheme.dark),
  ]) {
    for (final type in QuizType.values) {
      testWidgets('golden: ${type.value} solving screen in $name', (
        tester,
      ) async {
        await _open(tester, _page(_TypedRepository(_quiz(type)), theme: theme));
        await expectLater(
          find.byType(TakeQuizPage),
          matchesGoldenFile('goldens/assessment_${type.value}_$name.png'),
        );
        await _close(tester);
      });
    }

    testWidgets('golden: type selector in $name', (tester) async {
      await _open(
        tester,
        _page(
          _TypedRepository(_quiz(QuizType.quiz)),
          theme: theme,
          home: const CreateQuizPage(lectureId: 'lecture-1'),
        ),
      );
      await expectLater(
        find.byType(CreateQuizPage),
        matchesGoldenFile('goldens/assessment_type_selector_$name.png'),
      );
      await _close(tester);
    });
  }
}
