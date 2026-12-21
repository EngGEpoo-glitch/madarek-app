import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/core/error/failures.dart';
import 'package:madarek/core/providers/lecture_content_provider.dart';
import 'package:madarek/features/exam/data/answer_draft_store.dart';
import 'package:madarek/features/exam/data/exam_exit_repository.dart';
import 'package:madarek/features/exam/data/exam_start_repository.dart';
import 'package:madarek/features/exam/data/secure_screen.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_content_repository.dart';
import 'package:madarek/features/lecture/domain/repositories/lecture_content_repository.dart';
import 'package:madarek/features/lecture/presentation/pages/take_quiz_page.dart';
import 'package:madarek/features/student/data/repositories/mock_xp_repository.dart';
import 'package:madarek/features/student/presentation/providers/xp_providers.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';

class _Quiz extends MockLectureContentRepository {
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
}

/// A hand-in that succeeds and remembers the attempt it was given.
class _RecordingHandIn extends _Quiz {
  final attemptIds = <String?>[];

  @override
  Future<QuizSubmissionResult> submitQuiz({
    required String quizId,
    required Map<String, String> answers,
    String? attemptId,
  }) async {
    attemptIds.add(attemptId);
    return const QuizSubmissionResult(submissionId: 'sub-1', totalScore: 1);
  }
}

/// A hand-in whose reply never arrived: it may be saved, and the screen must
/// say exactly that instead of claiming a failure.
class _UnconfirmedHandIn extends _Quiz {
  @override
  Future<QuizSubmissionResult> submitQuiz({
    required String quizId,
    required Map<String, String> answers,
    String? attemptId,
  }) async => throw const UnconfirmedHandIn();
}

/// A hand-in that fails, which must not cost the student their answers.
class _FailingHandIn extends _Quiz {
  @override
  Future<QuizSubmissionResult> submitQuiz({
    required String quizId,
    required Map<String, String> answers,
    String? attemptId,
  }) async => throw const AppFailure('تعذر تسليم الاختبار.');
}

Widget _page({
  required LectureContentRepository content,
  required AnswerDraftStore drafts,
  String owner = 'student-a',
}) => ProviderScope(
  overrides: [
    lectureContentRepositoryProvider.overrideWithValue(content),
    answerDraftStoreProvider.overrideWithValue(drafts),
    draftOwnerProvider.overrideWithValue(owner),
    examStartRepositoryProvider.overrideWithValue(
      InMemoryExamStartRepository(startedAt: DateTime.now()),
    ),
    examExitRepositoryProvider.overrideWithValue(InMemoryExamExitRepository()),
    xpRepositoryProvider.overrideWithValue(MockXpRepository()),
    secureScreenProvider.overrideWithValue(const NoopSecureScreen()),
  ],
  child: const MaterialApp(home: TakeQuizPage(quizId: 'quiz-1')),
);

QuizAnswerDraft _draft(String answer) => QuizAnswerDraft(
  quizId: 'quiz-1',
  attemptId: 'attempt-7',
  answers: {'q1': answer},
  savedAt: DateTime.now(),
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
    'an answer written before the app closed comes back with its attempt',
    (tester) async {
      final drafts = InMemoryAnswerDraftStore();
      await drafts.save(owner: 'student-a', draft: _draft('٤'));
      final content = _RecordingHandIn();

      await _open(tester, _page(content: content, drafts: drafts));

      final restored = tester.widget<RadioListTile<String>>(
        find.widgetWithText(RadioListTile<String>, '٤'),
      );
      expect(restored.value, '٤');

      await tester.tap(find.byKey(const Key('submit-quiz')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('confirm-submit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // The attempt that survived the closing is the attempt that is handed in.
      expect(content.attemptIds, ['attempt-7']);
      await _close(tester);
    },
  );

  testWidgets('a draft belongs to the account that wrote it', (tester) async {
    final drafts = InMemoryAnswerDraftStore();
    await drafts.save(owner: 'student-a', draft: _draft('٤'));

    // The same phone, a different account: the answers are not this student's
    // to see, so the screen opens empty.
    await _open(
      tester,
      _page(content: _RecordingHandIn(), drafts: drafts, owner: 'student-b'),
    );

    final group = tester.widget<RadioGroup<String>>(
      find.byType(RadioGroup<String>),
    );
    expect(group.groupValue, isNot('٤'));
    await _close(tester);
  });

  testWidgets('an answer is written down as it is chosen', (tester) async {
    final drafts = InMemoryAnswerDraftStore();
    await _open(tester, _page(content: _RecordingHandIn(), drafts: drafts));

    await tester.tap(find.text('٤'));
    await tester.pump();

    final saved = await drafts.read(owner: 'student-a', quizId: 'quiz-1');
    expect(saved?.answers, {'q1': '٤'});
    expect(saved?.attemptId, isNotEmpty);
    await _close(tester);
  });

  testWidgets('a failed hand-in does not delete the draft', (tester) async {
    final drafts = InMemoryAnswerDraftStore();
    await _open(tester, _page(content: _FailingHandIn(), drafts: drafts));

    await tester.tap(find.text('٤'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('submit-quiz')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('confirm-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(await drafts.read(owner: 'student-a', quizId: 'quiz-1'), isNotNull);
    await _close(tester);
  });

  testWidgets('an unconfirmed hand-in says so and keeps the answers', (
    tester,
  ) async {
    final drafts = InMemoryAnswerDraftStore();
    await _open(tester, _page(content: _UnconfirmedHandIn(), drafts: drafts));

    await tester.tap(find.text('٤'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('submit-quiz')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('confirm-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('لم نتأكد من وصول تسليمك'), findsOneWidget);
    expect(find.text('تعذر تسليم الاختبار.'), findsNothing);
    final group = tester.widget<RadioGroup<String>>(
      find.byType(RadioGroup<String>),
    );
    expect(group.groupValue, '٤');
    expect(await drafts.read(owner: 'student-a', quizId: 'quiz-1'), isNotNull);
    await _close(tester);
  });

  testWidgets('a refused hand-in says it failed and keeps the answers', (
    tester,
  ) async {
    final drafts = InMemoryAnswerDraftStore();
    await _open(tester, _page(content: _FailingHandIn(), drafts: drafts));

    await tester.tap(find.text('٤'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('submit-quiz')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('confirm-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('تعذر تسليم الاختبار.'), findsOneWidget);
    expect(find.textContaining('لم نتأكد من وصول تسليمك'), findsNothing);
    final group = tester.widget<RadioGroup<String>>(
      find.byType(RadioGroup<String>),
    );
    expect(group.groupValue, '٤');
    await _close(tester);
  });

  testWidgets('the draft is removed once the hand-in is confirmed', (
    tester,
  ) async {
    final drafts = InMemoryAnswerDraftStore();
    await _open(tester, _page(content: _RecordingHandIn(), drafts: drafts));

    await tester.tap(find.text('٤'));
    await tester.pump();
    expect(await drafts.read(owner: 'student-a', quizId: 'quiz-1'), isNotNull);

    await tester.tap(find.byKey(const Key('submit-quiz')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('confirm-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(await drafts.read(owner: 'student-a', quizId: 'quiz-1'), isNull);
    await _close(tester);
  });
}
