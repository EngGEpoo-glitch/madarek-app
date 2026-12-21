import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/features/exam/data/secure_screen.dart';
import 'package:madarek/features/exam/presentation/widgets/secure_screen_scope.dart';
import 'package:madarek/features/lecture/presentation/pages/lecture_video_player_page.dart';

class _RecordingSecureScreen implements SecureScreen {
  final calls = <bool>[];

  @override
  Future<void> setEnabled(bool enabled) async => calls.add(enabled);
}

Widget _scoped(SecureScreen screen, {bool nested = false}) => ProviderScope(
  overrides: [secureScreenProvider.overrideWithValue(screen)],
  child: MaterialApp(
    home: SecureScreenScope(
      child: nested
          ? const SecureScreenScope(child: Scaffold(body: Text('فيديو')))
          : const Scaffold(body: Text('فيديو')),
    ),
  ),
);

void main() {
  testWidgets('a protected screen turns the flag on and back off', (
    tester,
  ) async {
    final screen = _RecordingSecureScreen();
    await tester.pumpWidget(_scoped(screen));
    expect(screen.calls, [true]);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(screen.calls, [true, false]);
  });

  testWidgets('the lecture video screen is protected while it is open', (
    tester,
  ) async {
    final screen = _RecordingSecureScreen();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [secureScreenProvider.overrideWithValue(screen)],
        child: const MaterialApp(
          home: LectureVideoPlayerPage(
            arguments: VideoPlayerRouteArgs(
              lectureId: 'lecture-1',
              // An unusable link still opens the screen; the flag is about
              // the screen, not about whether the video itself loaded.
              videoUrl: '',
              trackProgress: false,
            ),
          ),
        ),
      ),
    );
    expect(find.text('فيديو المحاضرة'), findsOneWidget);
    expect(screen.calls, [true]);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(screen.calls, [true, false]);
  });

  test('overlapping holders keep the flag until the last one leaves', () async {
    final calls = <bool>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformSecureScreen.channel, (call) async {
          calls.add((call.arguments as Map)['enabled'] as bool);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlatformSecureScreen.channel, null),
    );

    const screen = PlatformSecureScreen();
    await screen.setEnabled(true); // the video opens
    await screen.setEnabled(true); // a quiz opens over it
    expect(calls, [true]);

    await screen.setEnabled(false); // the video leaves first
    expect(calls, [true], reason: 'the quiz is still open');

    await screen.setEnabled(false); // the last holder leaves
    expect(calls, [true, false]);
  });
}
