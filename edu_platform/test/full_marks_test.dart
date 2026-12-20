import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/providers/lecture_content_provider.dart';
import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/celebration/domain/full_marks.dart';
import 'package:madarek/features/celebration/presentation/widgets/full_marks_celebration.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_content_repository.dart';
import 'package:madarek/features/lecture/presentation/pages/take_quiz_page.dart';
import 'package:madarek/features/student/data/repositories/mock_xp_repository.dart';
import 'package:madarek/features/student/presentation/providers/xp_providers.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';

/// Hands in whatever mark the test asks for, so the full-mark condition can be
/// checked from the screen the student actually sees.
class _ScoringContentRepository extends MockLectureContentRepository {
  _ScoringContentRepository({required this.score, required this.totalScore});

  final int? score;
  final int totalScore;

  @override
  Future<QuizSubmissionResult> submitQuiz({
    required String quizId,
    required Map<String, String> answers,
    String? attemptId,
  }) async => QuizSubmissionResult(
    submissionId: 'submission-001',
    totalScore: totalScore,
    score: score,
  );
}

Widget _celebration({
  int score = 10,
  int totalScore = 10,
  int? points,
  bool reducedMotion = false,
}) => MaterialApp(
  theme: AppTheme.light,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
    child: Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
  ),
  home: Scaffold(
    body: FullMarksCelebration(
      award: FullMarksAward(
        score: score,
        totalScore: totalScore,
        points: points,
      ),
    ),
  ),
);

Widget _quizPage({
  required int? score,
  required int totalScore,
  bool reducedMotion = false,
}) => ProviderScope(
  overrides: [
    lectureContentRepositoryProvider.overrideWithValue(
      _ScoringContentRepository(score: score, totalScore: totalScore),
    ),
    xpRepositoryProvider.overrideWithValue(MockXpRepository()),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: const TakeQuizPage(quizId: 'quiz-1'),
  ),
);

/// Answers the mock quiz and hands it in.
Future<void> _handInQuiz(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.tap(find.text('2'));
  await tester.pump();
  await tester.tap(find.byKey(const Key('submit-quiz')));
  await tester.pump();
  await tester.tap(find.byKey(const Key('confirm-submit')));
  await tester.pumpAndSettle();
}

void main() {
  group('the full-marks condition', () {
    test('a full mark is a full mark', () {
      expect(earnedFullMarks(score: 10, totalScore: 10), isTrue);
      expect(earnedFullMarks(score: 2, totalScore: 2), isTrue);
      expect(earnedFullMarks(score: 12, totalScore: 10), isTrue);
    });

    test('anything short of the full mark is not', () {
      expect(earnedFullMarks(score: 9, totalScore: 10), isFalse);
      expect(earnedFullMarks(score: 0, totalScore: 10), isFalse);
      expect(earnedFullMarks(score: 1, totalScore: 2), isFalse);
    });

    test('an ungraded hand-in is not a full mark', () {
      expect(earnedFullMarks(score: null, totalScore: 10), isFalse);
    });

    test('a result worth nothing cannot be a full mark', () {
      expect(earnedFullMarks(score: 0, totalScore: 0), isFalse);
      expect(earnedFullMarks(score: 5, totalScore: 0), isFalse);
    });

    test('the award is built only for a full mark', () {
      expect(FullMarksAward.from(score: 9, totalScore: 10), isNull);
      expect(FullMarksAward.from(score: null, totalScore: 10), isNull);
      final award = FullMarksAward.from(score: 10, totalScore: 10, points: 15);
      expect(award, isNotNull);
      expect(award!.markLabel, '10 من 10');
      expect(award.points, 15);
    });
  });

  group('the celebration', () {
    testWidgets('shows the title, the mark and the XP', (tester) async {
      await tester.pumpWidget(_celebration(points: 15));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('إنجاز جديد'), findsOneWidget);
      expect(find.text('العلامة الكاملة'), findsOneWidget);
      expect(find.text('10 من 10'), findsOneWidget);
      expect(find.text('وربحت 15 نقطة خبرة'), findsOneWidget);
      expect(find.byKey(const Key('full-marks-card')), findsOneWidget);
    });

    testWidgets('plays confetti when motion is allowed', (tester) async {
      await tester.pumpWidget(_celebration());
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const Key('full-marks-confetti')), findsOneWidget);
      // The animation runs, so the screen is not still at this point.
      expect(tester.hasRunningAnimations, isTrue);

      await tester.pumpAndSettle();
      expect(find.byKey(const Key('full-marks-confetti')), findsOneWidget);
    });

    testWidgets('drops the confetti and keeps the title when the device asks '
        'for reduced motion', (tester) async {
      await tester.pumpWidget(_celebration(reducedMotion: true));
      await tester.pump();

      expect(find.byKey(const Key('full-marks-confetti')), findsNothing);
      expect(find.text('العلامة الكاملة'), findsOneWidget);
      expect(find.text('10 من 10'), findsOneWidget);
      // Nothing is moving: the moment is still and calm.
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('the button closes it', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showFullMarksCelebration(
                    context,
                    const FullMarksAward(score: 10, totalScore: 10),
                  ),
                  child: const Text('افتح'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();
      expect(find.text('العلامة الكاملة'), findsOneWidget);

      await tester.tap(find.byKey(const Key('full-marks-done')));
      await tester.pumpAndSettle();
      expect(find.text('العلامة الكاملة'), findsNothing);
    });
  });

  group('the quiz hand-in', () {
    testWidgets('a full mark celebrates', (tester) async {
      await tester.pumpWidget(_quizPage(score: 2, totalScore: 2));
      await _handInQuiz(tester);

      expect(find.text('العلامة الكاملة'), findsOneWidget);
      expect(find.byKey(const Key('full-marks-card')), findsOneWidget);
      expect(find.text('2 من 2'), findsOneWidget);
      // The plain result dialog is not what a full mark gets.
      expect(find.text('نتيجة الاختبار'), findsNothing);
    });

    testWidgets('a mark short of full does not celebrate', (tester) async {
      await tester.pumpWidget(_quizPage(score: 1, totalScore: 2));
      await _handInQuiz(tester);

      expect(find.text('العلامة الكاملة'), findsNothing);
      expect(find.byKey(const Key('full-marks-card')), findsNothing);
      expect(find.text('نتيجة الاختبار'), findsOneWidget);
      expect(find.textContaining('درجتك: 1 من 2'), findsOneWidget);
    });

    testWidgets('an ungraded hand-in does not celebrate', (tester) async {
      await tester.pumpWidget(_quizPage(score: null, totalScore: 2));
      await _handInQuiz(tester);

      expect(find.text('العلامة الكاملة'), findsNothing);
      expect(find.text('تم التسليم'), findsOneWidget);
    });

    testWidgets('a full mark with motion off still gets the title', (
      tester,
    ) async {
      await tester.pumpWidget(
        _quizPage(score: 2, totalScore: 2, reducedMotion: true),
      );
      await _handInQuiz(tester);

      expect(find.text('العلامة الكاملة'), findsOneWidget);
      expect(find.byKey(const Key('full-marks-confetti')), findsNothing);
    });
  });
}
