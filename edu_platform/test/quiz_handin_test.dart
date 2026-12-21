import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/core/error/failures.dart';
import 'package:madarek/core/providers/lecture_content_provider.dart';
import 'package:madarek/features/exam/data/exam_exit_repository.dart';
import 'package:madarek/features/exam/data/exam_start_repository.dart';
import 'package:madarek/features/exam/data/secure_screen.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_content_repository.dart';
import 'package:madarek/features/lecture/domain/repositories/lecture_content_repository.dart';
import 'package:madarek/features/lecture/presentation/pages/take_quiz_page.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';

/// A hand-in that fails, and remembers what it was asked to send. The answers
/// are the student's work: a failure must leave them on the screen and the
/// retry must carry the same attempt, so the server sees one hand-in and not
/// two.
class _FailingHandIn extends MockLectureContentRepository {
  final attemptIds = <String?>[];
  final sentAnswers = <Map<String, String>>[];

  @override
  Future<LectureQuiz> getQuiz(String quizId) async => LectureQuiz(
    id: quizId,
    lectureId: 'lecture-1',
    teacherId: 'teacher-1',
    title: 'كويز',
    type: QuizType.quiz,
    timeLimitMinutes: 0,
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
  }) async {
    attemptIds.add(attemptId);
    sentAnswers.add(Map.of(answers));
    throw const AppFailure('تعذر تسليم الاختبار.');
  }
}

Widget _page(LectureContentRepository content) => ProviderScope(
  overrides: [
    lectureContentRepositoryProvider.overrideWithValue(content),
    examStartRepositoryProvider.overrideWithValue(
      InMemoryExamStartRepository(startedAt: DateTime.now()),
    ),
    examExitRepositoryProvider.overrideWithValue(InMemoryExamExitRepository()),
    secureScreenProvider.overrideWithValue(const NoopSecureScreen()),
  ],
  child: const MaterialApp(home: TakeQuizPage(quizId: 'quiz-1')),
);

Future<void> _open(WidgetTester tester, Widget page) async {
  await tester.pumpWidget(page);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

void main() {
  testWidgets(
    'a failed hand-in keeps the answers and retries the same attempt',
    (tester) async {
      final content = _FailingHandIn();
      await _open(tester, _page(content));

      await tester.tap(find.text('٤'));
      await tester.pump();
      await tester.tap(find.byKey(const Key('submit-quiz')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('confirm-submit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // The failure is said out loud.
      expect(find.text('تعذر تسليم الاختبار.'), findsOneWidget);

      // The answer is still chosen and the hand-in can be tried again.
      final answer = tester.widget<RadioListTile<String>>(
        find.widgetWithText(RadioListTile<String>, '٤'),
      );
      expect(answer.value, '٤');
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'التسليم'))
            .onPressed,
        isNotNull,
      );

      await tester.tap(find.byKey(const Key('submit-quiz')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('confirm-submit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Two attempts, the same answers, the same attempt id: the retry writes the
      // same document instead of handing the work in a second time.
      expect(content.attemptIds.length, 2);
      expect(content.attemptIds.first, isNotNull);
      expect(content.attemptIds.first, content.attemptIds.last);
      expect(content.sentAnswers.last, {'q1': '٤'});

      await _close(tester);
    },
  );
}
