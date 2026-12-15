import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';

import '../domain/app_update.dart';

/// Where the newest `version.json` lives.
///
/// It is a plain file in the repository on the main branch, not an asset of a
/// release: releases stay drafts until he approves one, so a draft release must
/// never be what the update check depends on. Bumping this file on main is the
/// one step that announces a build, and the APK link inside it can point at a
/// release asset once that release is actually published.
const latestVersionUrl =
    'https://raw.githubusercontent.com/EngGEpoo-glitch/madarek-app/main/version.json';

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
      // raw.githubusercontent caches for a few minutes; the stamp keeps a
      // freshly bumped manifest from being missed right after a release.
      final url = Uri.parse(latestVersionUrl).replace(
        queryParameters: {
          't': '${DateTime.now().millisecondsSinceEpoch}',
        },
      );
      final request = await client
          .getUrl(url)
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
