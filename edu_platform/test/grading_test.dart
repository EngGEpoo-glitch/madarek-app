import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:madarek/core/error/failures.dart';
import 'package:madarek/core/providers/lecture_content_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/grading/data/repositories/mock_grading_repository.dart';
import 'package:madarek/features/grading/presentation/pages/grade_submission_page.dart';
import 'package:madarek/features/grading/presentation/pages/grading_queue_page.dart';
import 'package:madarek/features/grading/presentation/providers/grading_providers.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_content_repository.dart';
import 'package:madarek/features/student/presentation/pages/student_results_page.dart';
import 'package:madarek/shared/models/grading_submission.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';
import 'package:madarek/shared/models/quiz_result.dart';

const _questions = [
  QuizQuestion(
    id: 'q1',
    text: 'ما الوحدة الأساسية لبناء جسم الكائن الحي؟',
    type: QuizQuestionType.multipleChoice,
    options: ['الخلايا', 'الأنسجة'],
    correctAnswer: 'الخلايا',
    points: 2,
  ),
  QuizQuestion(
    id: 'q2',
    text: 'اشرح دور الكلوروفيل في ورقة النبات.',
    type: QuizQuestionType.shortAnswer,
    options: [],
    correctAnswer: 'يمتص الضوء',
    points: 3,
  ),
];

GradingSubmission _submission({
  Map<String, String> answers = const {},
  Map<String, int> questionScores = const {},
  int? score,
}) => GradingSubmission(
  id: 'submission-1',
  quizId: 'quiz-1',
  lectureId: 'lecture-1',
  studentId: 'student-1',
  studentName: 'سارة أحمد',
  quizTitle: 'امتحان الوحدة الأولى',
  type: QuizType.exam,
  totalScore: 5,
  questions: _questions,
  answers: answers,
  score: score,
  questionScores: questionScores,
  submittedAt: DateTime(2026, 12, 5, 10, 30),
);

Widget _page(Widget home, MockGradingRepository grading) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(MockAuthRepository()),
    gradingRepositoryProvider.overrideWithValue(grading),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: home,
  ),
);

Widget _routerApp(MockGradingRepository grading) {
  final router = GoRouter(
    initialLocation: '/teacher/grading',
    routes: [
      GoRoute(
        path: '/teacher/grading',
        builder: (context, state) => const GradingQueuePage(),
      ),
      GoRoute(
        path: '/teacher/grading/:submissionId',
        builder: (context, state) => GradeSubmissionPage(
          submissionId: state.pathParameters['submissionId']!,
        ),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(MockAuthRepository()),
      gradingRepositoryProvider.overrideWithValue(grading),
    ],
    child: MaterialApp.router(
      theme: AppTheme.light,
      routerConfig: router,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
    ),
  );
}

void main() {
  group('the automatic mark', () {
    test('a matching multiple-choice answer earns its points', () {
      final submission = _submission(answers: const {'q1': 'الخلايا'});
      expect(submission.autoPointsFor(_questions[0]), 2);
    });

    test('a wrong multiple-choice answer earns nothing', () {
      final submission = _submission(answers: const {'q1': 'الأنسجة'});
      expect(submission.autoPointsFor(_questions[0]), 0);
    });

    test('a short answer that matches the key earns its points', () {
      final submission = _submission(answers: const {'q2': '  يمتص الضوء '});
      expect(submission.autoPointsFor(_questions[1]), 3);
    });

    test('a paraphrased short answer waits for the teacher', () {
      final submission = _submission(
        answers: const {'q2': 'يقوم بامتصاص الطاقة الضوئية'},
      );
      expect(submission.autoPointsFor(_questions[1]), 0);
    });

    test('a stored mark wins over the automatic one', () {
      final submission = _submission(
        answers: const {'q2': 'يقوم بامتصاص الطاقة الضوئية'},
        questionScores: const {'q2': 2},
      );
      expect(submission.pointsFor(_questions[1]), 2);
    });

    test('the draft total adds the automatic marks and the stored ones', () {
      final submission = _submission(
        answers: const {'q1': 'الخلايا', 'q2': 'يقوم بامتصاص الطاقة الضوئية'},
        questionScores: const {'q2': 1},
      );
      expect(submission.draftTotal, 3);
      expect(submission.draftMarks(), {'q1': 2, 'q2': 1});
    });
  });

  group('the mock grading repository', () {
    test('saving marks computes the grade from them', () async {
      final repository = MockGradingRepository();
      await repository.saveGrades(
        submissionId: 'grading-sub-1',
        questionScores: const {'q1': 2, 'q2': 0, 'q3': 2},
      );
      final saved = await repository.getSubmission('grading-sub-1');
      expect(saved.score, 4);
      expect(saved.isGraded, isTrue);
      expect(saved.gradedAt, isNotNull);
      expect(saved.questionScores['q3'], 2);
    });

    test('marks beyond the assessment are refused', () async {
      final repository = MockGradingRepository();
      await expectLater(
        repository.saveGrades(
          submissionId: 'grading-sub-1',
          questionScores: const {'q1': 9, 'q2': 9},
        ),
        throwsA(isA<AppFailure>()),
      );
    });
  });

  testWidgets('the grading queue shows what is waiting and what is graded', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _page(const GradingQueuePage(), MockGradingRepository()),
    );
    await tester.pumpAndSettle();

    expect(find.text('قيد التصحيح (2)'), findsOneWidget);
    expect(find.text('سارة أحمد'), findsOneWidget);
    expect(find.textContaining('امتحان الوحدة الأولى'), findsOneWidget);
    expect(find.text('تم تصحيحها'), findsOneWidget);
    expect(find.text('يوسف حسن'), findsOneWidget);
    expect(find.textContaining('4 من 6'), findsOneWidget);
  });

  testWidgets('the teacher overrides a short-answer mark and saves the grade', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final grading = MockGradingRepository();
    await tester.pumpWidget(_routerApp(grading));
    await tester.pumpAndSettle();

    await tester.tap(find.text('سارة أحمد'));
    await tester.pumpAndSettle();

    expect(find.text('إجابة قصيرة — تحتاج إلى تصحيحك'), findsOneWidget);
    expect(find.text('إجابة الطالب'), findsWidgets);
    expect(find.textContaining('2 من 7'), findsOneWidget);

    final plus = find.byKey(const Key('mark-plus-q3'));
    await tester.ensureVisible(plus);
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.tap(plus);
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('5 من 7'), findsOneWidget);

    await tester.tap(find.text('حفظ الدرجات'));
    await tester.pumpAndSettle();

    expect(find.text('تم حفظ الدرجات'), findsOneWidget);
    final saved = await grading.getSubmission('grading-sub-1');
    expect(saved.score, 5);
    expect(saved.questionScores['q3'], 3);
    expect(saved.isGraded, isTrue);
    expect(find.text('قيد التصحيح (1)'), findsOneWidget);
  });

  testWidgets('a graded submission shows the teacher grade to the student', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final grading = MockGradingRepository();
    await grading.saveGrades(
      submissionId: 'grading-sub-1',
      questionScores: const {'q1': 2, 'q2': 0, 'q3': 2},
    );
    final saved = await grading.getSubmission('grading-sub-1');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(MockAuthRepository()),
          lectureContentRepositoryProvider.overrideWithValue(
            _GradedResultsRepository(saved),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          home: const StudentResultsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('4 من 7'), findsOneWidget);
    expect(find.text('قيد التصحيح'), findsNothing);
  });
}

/// The student's results as they read after the teacher saved [submission]:
/// the same total the grading screen wrote.
class _GradedResultsRepository extends MockLectureContentRepository {
  _GradedResultsRepository(this.submission);

  final GradingSubmission submission;

  @override
  Future<List<QuizResult>> getStudentQuizResults() async => [
    QuizResult(
      id: submission.id,
      quizId: submission.quizId,
      lectureId: submission.lectureId,
      quizTitle: submission.quizTitle,
      type: submission.type,
      totalScore: submission.totalScore,
      score: submission.score,
      submittedAt: submission.submittedAt,
    ),
  ];
}
