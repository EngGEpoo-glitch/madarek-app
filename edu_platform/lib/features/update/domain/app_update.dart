/// What the app knows about the build it is running and the newest one.
class InstalledBuild {
  const InstalledBuild({required this.version, required this.build});

  final String version;
  final int build;

  /// "1.0.0 (4)": what the screens show, so a phone can be identified.
  String get label => '$version ($build)';
}

/// The newest published build, read from `version.json` on the latest release.
///
/// CI writes the file and every launch reads it, so it is parsed defensively:
/// anything unexpected makes it null and the app stays quiet instead of
/// offering an update it cannot install. Both the current field names
/// (versionCode, versionName, changelog) and the older ones (version, build,
/// notes) are accepted, so a release published by the old workflow still works.
class LatestBuild {
  const LatestBuild({
    required this.version,
    required this.build,
    this.notes,
    this.apkUrl,
    this.sha256,
    this.sizeBytes,
  });

  final String version;
  final int build;

  /// One short line about what changed, shown in the prompt.
  final String? notes;

  /// Where the APK is. Only https is kept: the app downloads it itself.
  final String? apkUrl;

  /// The sha256 of the APK file, lowercase hex. Checked after the download.
  final String? sha256;

  /// The size of the APK in bytes, as published. Checked after the download.
  final int? sizeBytes;

  static final _hex = RegExp(r'^[0-9a-fA-F]{64}$');

  /// Returns null for anything that is not a well-formed version file, so a
  /// broken or unexpected response never turns into a prompt.
  static LatestBuild? tryParse(Object? json) {
    if (json is! Map) return null;
    final version = json['versionName'] ?? json['version'];
    final build = json['versionCode'] ?? json['build'];
    if (version is! String || version.isEmpty) return null;
    if (build is! int || build < 0) return null;
    final notes = json['changelog'] ?? json['notes'];
    final apk = json['apkUrl'];
    final sha = json['sha256'];
    final size = json['sizeBytes'];
    return LatestBuild(
      version: version,
      build: build,
      notes: notes is String && notes.trim().isNotEmpty ? notes.trim() : null,
      apkUrl: apk is String && apk.startsWith('https://') ? apk : null,
      sha256: sha is String && _hex.hasMatch(sha) ? sha.toLowerCase() : null,
      sizeBytes: size is int && size > 0 ? size : null,
    );
  }
}

/// A newer build exists only when its build number is higher. The build number
/// is what the release process increments, so it alone decides.
bool isUpdateAvailable(InstalledBuild installed, LatestBuild? latest) =>
    latest != null && latest.build > installed.build;

/// What the manual check should tell the student.
enum UpdateCheckOutcome {
  /// A newer build is published.
  newer,

  /// The manifest arrived and this phone already runs it.
  current,

  /// The check itself failed: offline, or neither address answered with a
  /// well-formed manifest. This is never reported as "up to date".
  unreachable,
}

/// The one place that decides what a check came back with, so "you are up to
/// date" can only ever be said about a manifest that actually arrived.
UpdateCheckOutcome decideUpdateCheck({
  required InstalledBuild? installed,
  required LatestBuild? latest,
}) {
  if (installed == null || latest == null) {
    return UpdateCheckOutcome.unreachable;
  }
  return latest.build > installed.build
      ? UpdateCheckOutcome.newer
      : UpdateCheckOutcome.current;
}
