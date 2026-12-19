import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';

import '../domain/app_update.dart';
import '../domain/manifest_signature.dart';

/// Where the newest `version.json` lives, primary first.
///
/// The release asset is primary because every push to main publishes a release,
/// and the version.json inside it was generated for that exact APK: its
/// versionCode, sha256 and size belong to the file next to it. Nothing has to be
/// committed back to main, so there is no step to forget and no rebuild loop.
const releaseVersionUrl =
    'https://github.com/EngGEpoo-glitch/madarek-app/releases/latest/download/version.json';

/// The second try, a plain file in the repository on main. It is only a
/// fallback: the release asset above is the one that always matches a published
/// APK.
const repositoryVersionUrl =
    'https://raw.githubusercontent.com/EngGEpoo-glitch/madarek-app/main/version.json';

/// The Android ABI name of the processor this build is running on, or null
/// anywhere else. The manifest keys its per-processor APKs by these names.
String? currentAbi() => switch (Abi.current()) {
  Abi.androidArm64 => 'arm64-v8a',
  Abi.androidArm => 'armeabi-v7a',
  Abi.androidX64 => 'x86_64',
  _ => null,
};

abstract class UpdateSource {
  Future<InstalledBuild?> installedBuild();
  Future<LatestBuild?> latestBuild();
}

/// Reads the installed build from the app itself and the newest one over HTTP.
/// Every failure (offline, timeout, bad file) is a quiet null.
class HttpUpdateSource implements UpdateSource {
  const HttpUpdateSource({
    this.publicKey = trustedManifestPublicKey,
    this.addresses = const [releaseVersionUrl, repositoryVersionUrl],
  });

  /// The key every manifest is checked against. A test passes its own; a build
  /// passes the one pinned at compile time.
  final String publicKey;

  /// Where to look for the newest manifest, primary first.
  final List<String> addresses;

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

  /// The newest published build, or null when neither address answered with a
  /// well-formed manifest. A null here means the check itself failed, and the
  /// screens say exactly that: "up to date" is only ever said about a manifest
  /// that actually arrived.
  @override
  Future<LatestBuild?> latestBuild() async {
    for (final address in addresses) {
      final manifest = await _readManifest(address);
      if (manifest != null) return manifest;
    }
    return null;
  }

  Future<LatestBuild?> _readManifest(String address) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      // Both hosts cache for a few minutes; the stamp keeps a freshly published
      // manifest from being missed right after a release.
      final url = Uri.parse(address).replace(
        queryParameters: {'t': '${DateTime.now().millisecondsSinceEpoch}'},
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
      if (body.length > 8192) return null;
      final decoded = jsonDecode(body);
      // A manifest that cannot be verified is not a manifest, and that includes
      // a build with no pinned key: it refuses every manifest instead of
      // trusting one. An update the app cannot check is a way in, so "no key"
      // must never mean "any key". The build refuses to be published without
      // the key at all; this is the second lock on the same door.
      if (decoded is! Map) return null;
      final refusal = await verifyManifestSignature(
        decoded.cast<String, Object?>(),
        publicKey: publicKey,
      );
      if (refusal != null) return null;
      return LatestBuild.tryParse(decoded)?.forAbi(currentAbi());
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
