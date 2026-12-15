import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/features/update/data/update_source.dart';
import 'package:madarek/features/update/domain/app_update.dart';

void main() {
  const installed = InstalledBuild(version: '1.0.0', build: 2006);
  const sha =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

  group('the version comparison', () {
    test('a higher build is an update', () {
      expect(
        isUpdateAvailable(
          installed,
          const LatestBuild(version: '1.0.0', build: 2007),
        ),
        isTrue,
      );
    });

    test('the same build is not an update', () {
      expect(
        isUpdateAvailable(
          installed,
          const LatestBuild(version: '1.0.0', build: 2006),
        ),
        isFalse,
      );
    });

    test('an older build is never offered, whatever its version name says', () {
      expect(
        isUpdateAvailable(
          installed,
          const LatestBuild(version: '9.9.9', build: 25),
        ),
        isFalse,
      );
    });

    test('no manifest at all is not an update', () {
      expect(isUpdateAvailable(installed, null), isFalse);
    });
  });

  group('the manifest the app reads', () {
    test('the current shape parses whole', () {
      final manifest = LatestBuild.tryParse({
        'versionCode': 2010,
        'versionName': '1.1.0',
        'changelog': 'إصلاح تسليم الامتحان.',
        'apkUrl': 'https://example.test/madarek.apk',
        'sha256': sha,
        'sizeBytes': 24117248,
      });
      expect(manifest, isNotNull);
      expect(manifest!.build, 2010);
      expect(manifest.version, '1.1.0');
      expect(manifest.notes, 'إصلاح تسليم الامتحان.');
      expect(manifest.apkUrl, 'https://example.test/madarek.apk');
      expect(manifest.sha256, sha);
      expect(manifest.sizeBytes, 24117248);
    });

    test('the older shape still parses, so an old release is not ignored', () {
      final manifest = LatestBuild.tryParse({
        'version': '1.0.0',
        'build': 2012,
        'notes': 'بناء تلقائي.',
      });
      expect(manifest?.build, 2012);
      expect(manifest?.version, '1.0.0');
      expect(manifest?.notes, 'بناء تلقائي.');
      expect(manifest?.apkUrl, isNull);
      expect(manifest?.sha256, isNull);
    });

    test('the sha is kept only when it is a whole sha256', () {
      expect(
        LatestBuild.tryParse({'version': '1.0.0', 'build': 3, 'sha256': 'abc'})
            ?.sha256,
        isNull,
      );
      expect(
        LatestBuild.tryParse({
          'version': '1.0.0',
          'build': 3,
          'sha256': sha.toUpperCase(),
        })?.sha256,
        sha,
      );
    });

    test('an insecure download link is dropped, not used', () {
      expect(
        LatestBuild.tryParse({
          'version': '1.0.0',
          'build': 3,
          'apkUrl': 'http://example.test/madarek.apk',
        })?.apkUrl,
        isNull,
      );
    });

    test('a size that is not a positive number is dropped', () {
      expect(
        LatestBuild.tryParse({'version': '1.0.0', 'build': 3, 'sizeBytes': 0})
            ?.sizeBytes,
        isNull,
      );
      expect(
        LatestBuild.tryParse({
          'version': '1.0.0',
          'build': 3,
          'sizeBytes': '24000000',
        })?.sizeBytes,
        isNull,
      );
    });

    test('a malformed manifest is null, never a prompt', () {
      for (final broken in <Object?>[
        null,
        'x',
        42,
        <String>[],
        <String, Object?>{},
        {'version': '1.0.0'},
        {'build': 2010},
        {'version': '', 'build': 2010},
        {'version': '1.0.0', 'build': '2010'},
        {'version': '1.0.0', 'build': -1},
        {'version': 1, 'build': 2010},
        {'versionCode': 2010},
        {'versionName': '1.0.0', 'versionCode': 2010.5},
      ]) {
        expect(
          LatestBuild.tryParse(broken),
          isNull,
          reason: 'accepted $broken',
        );
      }
    });
  });

  test('the manifest is the published release first, the repository second', () {
    expect(
      releaseVersionUrl,
      'https://github.com/EngGEpoo-glitch/madarek-app/releases/latest/download/version.json',
    );
    expect(
      repositoryVersionUrl.startsWith('https://raw.githubusercontent.com/'),
      isTrue,
    );
    expect(repositoryVersionUrl, endsWith('/main/version.json'));
  });

  group('what the manual check says', () {
    test('a failed check is never reported as up to date', () {
      expect(
        decideUpdateCheck(installed: installed, latest: null),
        UpdateCheckOutcome.unreachable,
      );
      expect(
        decideUpdateCheck(installed: null, latest: null),
        UpdateCheckOutcome.unreachable,
      );
      expect(
        decideUpdateCheck(
          installed: null,
          latest: const LatestBuild(version: '1.0.0', build: 3000),
        ),
        UpdateCheckOutcome.unreachable,
      );
    });

    test('a manifest that arrived is compared to the installed build', () {
      expect(
        decideUpdateCheck(
          installed: installed,
          latest: const LatestBuild(version: '1.0.0', build: 2007),
        ),
        UpdateCheckOutcome.newer,
      );
      expect(
        decideUpdateCheck(
          installed: installed,
          latest: const LatestBuild(version: '1.0.0', build: 2006),
        ),
        UpdateCheckOutcome.current,
      );
    });
  });
}
