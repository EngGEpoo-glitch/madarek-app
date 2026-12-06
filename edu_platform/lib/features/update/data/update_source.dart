import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';

import '../domain/app_update.dart';

/// Where the newest `version.json` lives: an asset of the latest GitHub
/// release, so publishing a release is all it takes to announce a build.
const latestVersionUrl =
    'https://github.com/EngGEpoo-glitch/madarek-app/releases/latest/download/version.json';

/// The one link the "update" button opens.
const latestApkUrl =
    'https://github.com/EngGEpoo-glitch/madarek-app/releases/latest/download/madarek.apk';

abstract class UpdateSource {
  Future<InstalledBuild?> installedBuild();
  Future<LatestBuild?> latestBuild();
}

/// Reads the installed build from the app itself and the newest one over HTTP.
/// Every failure (offline, timeout, bad file) is a quiet null.
class HttpUpdateSource implements UpdateSource {
  @override
  Future<InstalledBuild?> installedBuild() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final build = int.tryParse(info.buildNumber);
      if (build == null) return null;
      return InstalledBuild(version: info.version, build: build);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<LatestBuild?> latestBuild() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client
          .getUrl(Uri.parse(latestVersionUrl))
          .timeout(const Duration(seconds: 8));
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      if (response.statusCode != 200) {
        await response.drain<void>();
        return null;
      }
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 8));
      if (body.length > 4096) return null;
      return LatestBuild.tryParse(jsonDecode(body));
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
