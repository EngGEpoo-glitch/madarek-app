import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/providers/auth_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/grading/data/repositories/mock_grading_repository.dart';
import 'package:madarek/features/grading/presentation/pages/grading_queue_page.dart';
import 'package:madarek/features/grading/presentation/providers/grading_providers.dart';
import 'package:madarek/shared/models/app_user.dart';
import 'package:madarek/shared/models/grading_submission.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';

GradingSubmission _submission(int index) => GradingSubmission(
  id: 'sub-${index.toString().padLeft(3, '0')}',
  quizId: 'quiz-1',
  lectureId: 'lecture-1',
  studentId: 'student-${index.toString().padLeft(3, '0')}',
  studentName: 'طالب رقم $index',
  quizTitle: 'امتحان رقم $index',
  type: QuizType.exam,
  totalScore: 10,
  questions: const [],
  answers: const {},
  submittedAt: DateTime(2026, 12, 1),
);

void main() {
  testWidgets('a long queue opens one page and loads the rest on request', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(MockAuthRepository()),
          gradingRepositoryProvider.overrideWithValue(
            MockGradingRepository(
              submissions: [
                for (var index = 1; index <= 60; index++) _submission(index),
              ],
            ),
          ),
          authControllerProvider.overrideWith(
            (ref) => AuthController(MockAuthRepository())
              ..syncUser(
                const AppUser(
                  id: 'teacher-001',
                  name: 'مدرس',
                  role: UserRole.teacher,
                ),
              ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          home: const GradingQueuePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The queue says older hand-ins are still unread instead of pretending the
    // loaded page is everything.
    expect(find.text('فيه تسليمات أقدم لسه ما اتحمّلتش.'), findsOneWidget);
    expect(find.text('امتحان رقم 60'), findsNothing);

    final list = find.byType(Scrollable).first;
    final more = find.byKey(const Key('load-more-submissions'));
    await tester.scrollUntilVisible(more, 400, scrollable: list);
    await tester.tap(more);
    await tester.pumpAndSettle();

    // The older hand-ins arrived, so nothing is left to ask for and the screen
    // stops saying some are missing.
    expect(find.text('فيه تسليمات أقدم لسه ما اتحمّلتش.'), findsNothing);
    expect(find.byKey(const Key('load-more-submissions')), findsNothing);
  });

  test('the queue hands out fifty at a time and then the rest', () async {
    final repository = MockGradingRepository(
      submissions: [for (var index = 1; index <= 60; index++) _submission(index)],
    );

    final first = await repository.getSubmissionsToGrade();
    expect(first.submissions, hasLength(50));
    expect(first.hasMore, isTrue);

    final second = await repository.getSubmissionsToGrade(cursor: first.cursor);
    expect(second.submissions, hasLength(10));
    expect(second.hasMore, isFalse);

    // Nothing is handed out twice.
    final ids = {...first.submissions.map((s) => s.id), ...second.submissions.map((s) => s.id)};
    expect(ids, hasLength(60));
  });
}
