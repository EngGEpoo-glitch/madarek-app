import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/features/exam/data/exam_exit_repository.dart';
import 'package:madarek/features/exam/data/secure_screen.dart';
import 'package:madarek/features/exam/presentation/widgets/exam_exit_notice.dart';
import 'package:madarek/features/exam/presentation/widgets/exam_guard.dart';

class _FakeExits implements ExamExitRepository {
  _FakeExits({this.count = 0, this.fails = false, this.throws = false});

  final int? count;
  final bool fails;
  final bool throws;
  final recorded = <int>[];

  @override
  Future<void> recordExit({
    required String quizId,
    required int exitNumber,
  }) async {
    if (throws) throw Exception('offline');
    recorded.add(exitNumber);
  }

  @override
  Future<int?> countExits({
    required String studentId,
    required String quizId,
  }) async {
    if (throws) throw Exception('offline');
    return fails ? null : count;
  }
}

Widget _notice(ExamExitRepository exits) => ProviderScope(
  overrides: [examExitRepositoryProvider.overrideWithValue(exits)],
  child: const MaterialApp(
    home: Scaffold(
      body: ExamExitNotice(studentId: 'student-1', quizId: 'quiz-1'),
    ),
  ),
);

void main() {
  test('the count reads the way Arabic counts it', () {
    expect(examExitLabel(1), 'خرج من الاختبار مرة واحدة');
    expect(examExitLabel(2), 'خرج من الاختبار مرتين');
    expect(examExitLabel(3), 'خرج من الاختبار 3 مرات');
    expect(examExitLabel(10), 'خرج من الاختبار 10 مرات');
    expect(examExitLabel(11), 'خرج من الاختبار 11 مرة');
  });

  testWidgets('a clean exam says so', (tester) async {
    await tester.pumpWidget(_notice(_FakeExits(count: 0)));
    await tester.pumpAndSettle();
    expect(find.text('لم يخرج من الاختبار'), findsOneWidget);
  });

  testWidgets('a student who left is named with the count', (tester) async {
    await tester.pumpWidget(_notice(_FakeExits(count: 2)));
    await tester.pumpAndSettle();
    expect(find.text('خرج من الاختبار مرتين'), findsOneWidget);
  });

  testWidgets('unreadable records never look like a clean exam', (
    tester,
  ) async {
    await tester.pumpWidget(_notice(_FakeExits(fails: true)));
    await tester.pumpAndSettle();
    expect(find.text('تعذر تحميل سجلات الخروج'), findsOneWidget);
    expect(find.text('لم يخرج من الاختبار'), findsNothing);
  });

  testWidgets('a read that throws is reported as unreadable, not as zero', (
    tester,
  ) async {
    await tester.pumpWidget(_notice(_FakeExits(throws: true)));
    await tester.pumpAndSettle();
    expect(find.text('تعذر تحميل سجلات الخروج'), findsOneWidget);
  });

  testWidgets('leaving the exam records the exit for the teacher', (
    tester,
  ) async {
    final exits = _FakeExits();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          secureScreenProvider.overrideWithValue(const NoopSecureScreen()),
          examExitRepositoryProvider.overrideWithValue(exits),
        ],
        child: const MaterialApp(
          home: ExamGuard(
            quizId: 'quiz-1',
            child: Scaffold(body: Text('سؤال')),
          ),
        ),
      ),
    );
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(exits.recorded, [1]);
  });

  testWidgets('a failed write does not block the exam', (tester) async {
    final exits = _FakeExits(throws: true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          secureScreenProvider.overrideWithValue(const NoopSecureScreen()),
          examExitRepositoryProvider.overrideWithValue(exits),
        ],
        child: const MaterialApp(
          home: ExamGuard(
            quizId: 'quiz-1',
            child: Scaffold(body: Text('سؤال')),
          ),
        ),
      ),
    );
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    // The warning still appears and the page is still there.
    expect(find.text('خرجت من الاختبار'), findsOneWidget);
    await tester.tap(find.text('متابعة الاختبار'));
    await tester.pumpAndSettle();
    expect(find.text('سؤال'), findsOneWidget);
  });
}
