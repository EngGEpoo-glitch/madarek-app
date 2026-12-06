class LectureProgress {
  const LectureProgress({
    required this.lectureId,
    required this.watchedPercent,
    required this.lastPositionSeconds,
    required this.durationSeconds,
    required this.completed,
  });

  final String lectureId;
  final double watchedPercent;
  final int lastPositionSeconds;
  final int durationSeconds;
  final bool completed;
}
