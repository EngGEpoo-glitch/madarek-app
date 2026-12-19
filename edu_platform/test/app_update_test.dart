import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/update/data/update_source.dart';
import 'package:madarek/features/update/domain/app_update.dart';
import 'package:madarek/features/update/presentation/providers/update_providers.dart';
import 'package:madarek/features/update/presentation/widgets/update_widgets.dart';

class _FakeSource implements UpdateSource {
  _FakeSource({this.installed, this.latest, this.throws = false});

  final InstalledBuild? installed;
  final LatestBuild? latest;
  final bool throws;

  @override
  Future<InstalledBuild?> installedBuild() async => installed;

  @override
  Future<LatestBuild?> latestBuild() async {
    if (throws) throw Exception('offline');
    return latest;
  }
}

Widget _host(UpdateSource source) => ProviderScope(
  overrides: [updateSourceProvider.overrideWithValue(source)],
  child: MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: const Scaffold(
      body: Column(children: [UpdateBanner(), VersionLabel()]),
    ),
  ),
);

void main() {
  const installed = InstalledBuild(version: '1.0.0', build: 4);

  test('only a higher build number counts as an update', () {
    expect(
      isUpdateAvailable(
        installed,
        const LatestBuild(version: '1.0.0', build: 5),
      ),
      isTrue,
    );
    expect(
      isUpdateAvailable(
        installed,
        const LatestBuild(version: '1.0.0', build: 4),
      ),
      isFalse,
    );
    expect(
      isUpdateAvailable(
        installed,
        const LatestBuild(version: '9.9.9', build: 3),
      ),
      isFalse,
    );
    expect(isUpdateAvailable(installed, null), isFalse);
  });

  test('a malformed version file is ignored, not turned into a prompt', () {
    expect(LatestBuild.tryParse('x'), isNull);
    expect(LatestBuild.tryParse({'version': '1.0.0'}), isNull);
    expect(LatestBuild.tryParse({'version': '', 'build': 3}), isNull);
    expect(LatestBuild.tryParse({'version': '1.0.0', 'build': '3'}), isNull);
    expect(LatestBuild.tryParse({'version': '1.0.0', 'build': -1}), isNull);
    final ok = LatestBuild.tryParse({'version': '1.2.0', 'build': 7});
    expect(ok?.build, 7);
    expect(ok?.notes, isNull);
  });

  test('the per-processor APK is chosen, universal stays the fallback', () {
    final sha = 'a' * 64;
    final latest = LatestBuild.tryParse({
      'versionName': '1.0.0',
      'versionCode': 2051,
      'apkUrl': 'https://example.com/madarek.apk',
      'sha256': sha,
      'sizeBytes': 62923577,
      'abis': {
        'arm64-v8a': {
          'apkUrl': 'https://example.com/madarek-arm64-v8a.apk',
          'sha256': 'b' * 64,
          'sizeBytes': 25000000,
        },
        'armeabi-v7a': {'apkUrl': 'http://insecure.example.com/x.apk'},
      },
    })!;
    final arm64 = latest.forAbi('arm64-v8a');
    expect(arm64.apkUrl, 'https://example.com/madarek-arm64-v8a.apk');
    expect(arm64.sha256, 'b' * 64);
    expect(arm64.sizeBytes, 25000000);
    expect(arm64.build, 2051);
    // No entry, an insecure entry, or no ABI at all: universal APK.
    expect(latest.forAbi('x86_64').apkUrl, 'https://example.com/madarek.apk');
    expect(
      latest.forAbi('armeabi-v7a').apkUrl,
      'https://example.com/madarek.apk',
    );
    expect(latest.forAbi(null).apkUrl, 'https://example.com/madarek.apk');
  });

  testWidgets('a newer build shows the prompt and the running version', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        _FakeSource(
          installed: installed,
          latest: const LatestBuild(version: '1.1.0', build: 9),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('update-banner')), findsOneWidget);
    expect(
      find.textContaining('يوجد إصدار أحدث من برهان (1.1.0)'),
      findsOneWidget,
    );
    expect(find.text('تحديث'), findsOneWidget);
    expect(find.text('الإصدار 1.0.0 (4)'), findsOneWidget);
  });

  testWidgets('a current app shows no prompt but still shows its version', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        _FakeSource(
          installed: installed,
          latest: const LatestBuild(version: '1.0.0', build: 4),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('update-banner')), findsNothing);
    expect(find.text('الإصدار 1.0.0 (4)'), findsOneWidget);
  });

  testWidgets('offline: no prompt, no error, nothing thrown', (tester) async {
    await tester.pumpWidget(
      _host(_FakeSource(installed: installed, throws: true)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('update-banner')), findsNothing);
    expect(find.text('الإصدار 1.0.0 (4)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unreadable installed build hides both without failing', (
    tester,
  ) async {
    await tester.pumpWidget(_host(_FakeSource()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('update-banner')), findsNothing);
    expect(find.textContaining('الإصدار'), findsNothing);
  });
}
