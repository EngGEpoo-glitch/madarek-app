import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:madarek/app.dart';
import 'package:madarek/core/providers/lecture_content_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_content_repository.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_repository.dart';
import 'package:madarek/features/student/data/repositories/mock_student_repository.dart';
import 'package:madarek/features/student/presentation/providers/student_providers.dart';
import 'package:madarek/features/student/presentation/pages/student_results_page.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';
import 'package:madarek/shared/models/quiz_result.dart';

Widget _app() => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(MockAuthRepository()),
    lectureRepositoryProvider.overrideWithValue(MockLectureRepository()),
    lectureContentRepositoryProvider.overrideWithValue(
      MockLectureContentRepository(),
    ),
    studentRepositoryProvider.overrideWithValue(MockStudentRepository()),
  ],
  child: const MadarekApp(),
);

Future<void> _openLogin(WidgetTester tester) async {
  await tester.pumpWidget(_app());
  await tester.pump(const Duration(milliseconds: 5600));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Password recovery sends a reset link and confirms it', (
    WidgetTester tester,
  ) async {
    await _openLogin(tester);

    await tester.tap(find.text('مدرس'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('نسيت كلمة المرور؟'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نسيت كلمة المرور؟'));
    await tester.pumpAndSettle();

    expect(find.text('إرسال الرابط'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'teacher@example.com');
    await tester.tap(find.text('إرسال الرابط'));
    await tester.pumpAndSettle();

    expect(find.textContaining('أرسلنا رابط إعادة تعيين'), findsOneWidget);
    expect(find.textContaining('teacher@example.com'), findsOneWidget);
  });

  testWidgets('Results list shows graded and ungraded submissions', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(MockAuthRepository()),
          lectureContentRepositoryProvider.overrideWithValue(
            _FakeResultsRepository(),
          ),
        ],
        child: MaterialApp(
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          home: const StudentResultsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('كويز تدريبي على الوحدة الأولى'), findsOneWidget);
    expect(find.textContaining('7 من 10'), findsOneWidget);
    expect(find.text('قيد التصحيح'), findsOneWidget);
    expect(find.text('من 20'), findsOneWidget);
  });

  testWidgets('A student can open their results from the dashboard', (
    WidgetTester tester,
  ) async {
    await _openLogin(tester);

    await tester.enterText(find.byType(TextField).first, 'student-001');
    await tester.enterText(find.byType(TextField).last, 'test-password');
    await tester.tap(find.text('دخول'));
    await tester.pumpAndSettle();

    expect(find.text('نتائجي'), findsOneWidget);
    await tester.tap(find.text('نتائجي'));
    await tester.pumpAndSettle();

    expect(find.textContaining('لم تسلّم أي اختبار بعد'), findsOneWidget);
  });
}

class _FakeResultsRepository extends MockLectureContentRepository {
  @override
  Future<List<QuizResult>> getStudentQuizResults() async => [
    QuizResult(
      id: 'submission-1',
      quizId: 'quiz-1',
      lectureId: 'lecture-1',
      quizTitle: 'كويز تدريبي على الوحدة الأولى',
      type: QuizType.quiz,
      totalScore: 10,
      score: 7,
      submittedAt: DateTime(2026, 12, 5),
    ),
    QuizResult(
      id: 'submission-2',
      quizId: 'quiz-2',
      lectureId: 'lecture-1',
      quizTitle: 'امتحان نصف الفصل الدراسي',
      type: QuizType.exam,
      totalScore: 20,
      submittedAt: DateTime(2026, 12, 4),
    ),
  ];
}
