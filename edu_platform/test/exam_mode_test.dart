import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/features/exam/data/exam_exit_repository.dart';
import 'package:madarek/features/exam/data/secure_screen.dart';
import 'package:madarek/features/exam/presentation/widgets/exam_guard.dart';

class _RecordingSecureScreen implements SecureScreen {
  final calls = <bool>[];

  @override
  Future<void> setEnabled(bool enabled) async => calls.add(enabled);
}

Widget _guarded(SecureScreen screen) => ProviderScope(
  overrides: [
    secureScreenProvider.overrideWithValue(screen),
    examExitRepositoryProvider.overrideWithValue(InMemoryExamExitRepository()),
  ],
  child: MaterialApp(
    home: ExamGuard(
      quizId: 'quiz-1',
      child: Scaffold(
        appBar: AppBar(title: const Text('حل الاختبار')),
        body: const Text('سؤال'),
      ),
    ),
  ),
);

Future<void> _leaveAndComeBack(WidgetTester tester) async {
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
}

void main() {
  test(
    'the platform screen protection is switched through the channel',
    () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlatformSecureScreen.channel, (call) async {
            calls.add(call);
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(PlatformSecureScreen.channel, null),
      );

      await const PlatformSecureScreen().setEnabled(true);
      await const PlatformSecureScreen().setEnabled(false);

      expect(calls.map((call) => call.method), ['setEnabled', 'setEnabled']);
      expect(calls.map((call) => (call.arguments as Map)['enabled']), [
        true,
        false,
      ]);
    },
  );

  testWidgets('an open exam turns the protection on and back off', (
    tester,
  ) async {
    final screen = _RecordingSecureScreen();
    await tester.pumpWidget(_guarded(screen));
    expect(screen.calls, [true]);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(screen.calls, [true, false]);
  });

  testWidgets('leaving the app during an exam warns when the student returns', (
    tester,
  ) async {
    await tester.pumpWidget(_guarded(_RecordingSecureScreen()));
    expect(find.text('خرجت من الاختبار'), findsNothing);

    await _leaveAndComeBack(tester);

    expect(find.text('خرجت من الاختبار'), findsOneWidget);
    expect(
      find.textContaining('لقد غادرت التطبيق أثناء الاختبار'),
      findsOneWidget,
    );

    await tester.tap(find.text('متابعة الاختبار'));
    await tester.pumpAndSettle();
    expect(find.text('خرجت من الاختبار'), findsNothing);
    // The exam itself is still on screen behind the warning.
    expect(find.text('سؤال'), findsOneWidget);
  });

  testWidgets('a second exit is counted in the warning', (tester) async {
    await tester.pumpWidget(_guarded(_RecordingSecureScreen()));
    await _leaveAndComeBack(tester);
    await tester.tap(find.text('متابعة الاختبار'));
    await tester.pumpAndSettle();

    await _leaveAndComeBack(tester);
    expect(find.textContaining('عدد مرات الخروج: 2'), findsOneWidget);
  });

  testWidgets('staying inside the app never warns', (tester) async {
    await tester.pumpWidget(_guarded(_RecordingSecureScreen()));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('خرجت من الاختبار'), findsNothing);
  });

  testWidgets('back asks before throwing the answers away', (tester) async {
    await tester.pumpWidget(_guarded(_RecordingSecureScreen()));

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('إنهاء الاختبار؟'), findsOneWidget);

    await tester.tap(find.text('متابعة الاختبار'));
    await tester.pumpAndSettle();
    expect(find.text('إنهاء الاختبار؟'), findsNothing);
    expect(find.text('سؤال'), findsOneWidget);
  });

  testWidgets('the exam says the screenshots are blocked', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ExamModeBanner())),
    );
    expect(
      find.text('وضع الاختبار مُفعَّل: لقطات الشاشة محجوبة أثناء الحل'),
      findsOneWidget,
    );
  });
}
