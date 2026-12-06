/// What the app knows about the build it is running and the newest one.
class InstalledBuild {
  const InstalledBuild({required this.version, required this.build});

  final String version;
  final int build;

  /// "1.0.0 (4)": what the screens show, so a phone can be identified.
  String get label => '$version ($build)';
}

/// The newest published build, read from `version.json` on the latest release.
class LatestBuild {
  const LatestBuild({required this.version, required this.build, this.notes});

  final String version;
  final int build;
  final String? notes;

  /// Returns null for anything that is not a well-formed version file, so a
  /// broken or unexpected response never turns into a prompt.
  static LatestBuild? tryParse(Object? json) {
    if (json is! Map) return null;
    final version = json['version'];
    final build = json['build'];
    if (version is! String || version.isEmpty) return null;
    if (build is! int || build < 0) return null;
    final notes = json['notes'];
    return LatestBuild(
      version: version,
      build: build,
      notes: notes is String && notes.trim().isNotEmpty ? notes.trim() : null,
    );
  }
}

/// A newer build exists only when its build number is higher. The build number
/// is what the release process increments, so it alone decides.
bool isUpdateAvailable(InstalledBuild installed, LatestBuild? latest) =>
    latest != null && latest.build > installed.build;
