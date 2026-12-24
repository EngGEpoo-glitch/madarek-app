class LectureProgress {
  const LectureProgress({
    required this.lectureId,
    required this.watchedPercent,
    required this.lastPositionSeconds,
    required this.durationSeconds,
    required this.completed,
    this.watchedIntervals = const [],
  });

  final String lectureId;

  /// Real watched fraction: the union of stretches that actually played,
  /// not the furthest position reached. Seeking earns nothing here. This
  /// is the number the 80% quiz gate and 90% attendance gate read.
  final double watchedPercent;

  /// Where the student stopped — the resume point only. It may be ahead
  /// of [watchedPercent] (they seeked) or behind it (they rewound), and
  /// it moves backwards freely.
  final int lastPositionSeconds;
  final int durationSeconds;
  final bool completed;

  /// The played stretches behind [watchedPercent], flat
  /// `[start, end, ...]` in seconds. Empty on progress written by an
  /// older build, whose [watchedPercent] is credited as-is.
  final List<int> watchedIntervals;
}
