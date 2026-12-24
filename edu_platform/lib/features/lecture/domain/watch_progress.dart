// Real watched time, kept apart from the resume position.
//
// Two different numbers, never mixed:
//  * the resume position — where the student stopped, so re-entering the
//    lecture starts exactly there;
//  * the real watched percent — the union of the stretches that actually
//    played. Seeking forward earns nothing, and re-watching a stretch
//    earns nothing twice. The 80% quiz gate and the 90% attendance gate
//    read this number (stored as `watchedPercent`, the field every gate
//    already reads), while `lastPositionSeconds` is only the resume point
//    and may move backwards when the student rewinds.
//
// Stretches are stored flat — `[start, end, start, end, ...]` in whole
// seconds — in `watchedIntervals`, so the union survives leaving and
// re-entering. Progress written by an older build has no intervals: its
// `watchedPercent` was the furthest position reached, so it is credited
// as the stretch from the start to that point. A student who had already
// opened the quiz or attendance under the old meaning keeps it open.

/// The most stretches kept. Adjacent stretches merge as they play, so a
/// lecture watched in order stays one stretch; the cap only bites a
/// student hopping around hundreds of times, and then the smallest gaps
/// merge first (crediting at most a few unplayed seconds).
const int maxWatchedIntervals = 60;

/// Where playback restarts. Stopping inside the last five seconds counts
/// as finished: the resume point resets to the start (the watched credit
/// stays), instead of reopening on the end screen.
int resumePositionSeconds({
  required int lastPositionSeconds,
  required int durationSeconds,
}) {
  if (lastPositionSeconds <= 0) return 0;
  if (durationSeconds <= 0) return lastPositionSeconds;
  if (durationSeconds - lastPositionSeconds <= 5) return 0;
  return lastPositionSeconds > durationSeconds
      ? durationSeconds
      : lastPositionSeconds;
}

/// Merges flat `[start, end, ...]` stretches into a sorted, disjoint,
/// capped flat list. Malformed pairs (end <= start, negatives) are dropped
/// and stretches are clamped to [durationSeconds] when it is known.
List<int> mergeWatchedIntervals(Iterable<int> flat, {int durationSeconds = 0}) {
  final list = flat.toList();
  final stretches = <(int, int)>[];
  for (var i = 0; i + 1 < list.length; i += 2) {
    var start = list[i];
    var end = list[i + 1];
    if (start < 0) start = 0;
    if (durationSeconds > 0 && end > durationSeconds) end = durationSeconds;
    if (end > start) stretches.add((start, end));
  }
  if (stretches.isEmpty) return const [];
  stretches.sort((a, b) => a.$1.compareTo(b.$1));
  final merged = <(int, int)>[stretches.first];
  for (final stretch in stretches.skip(1)) {
    final last = merged.last;
    // A gap of a second or two is tick rounding, not skipped video.
    if (stretch.$1 <= last.$2 + 2) {
      if (stretch.$2 > last.$2) {
        merged[merged.length - 1] = (last.$1, stretch.$2);
      }
    } else {
      merged.add(stretch);
    }
  }
  while (merged.length > maxWatchedIntervals) {
    var smallestGap = 1 << 62;
    var smallestIndex = 0;
    for (var i = 0; i + 1 < merged.length; i++) {
      final gap = merged[i + 1].$1 - merged[i].$2;
      if (gap < smallestGap) {
        smallestGap = gap;
        smallestIndex = i;
      }
    }
    merged[smallestIndex] = (
      merged[smallestIndex].$1,
      merged[smallestIndex + 1].$2,
    );
    merged.removeAt(smallestIndex + 1);
  }
  return [
    for (final stretch in merged) ...[stretch.$1, stretch.$2],
  ];
}

/// Whole seconds covered by flat stretches.
int watchedSecondsOf(Iterable<int> flat) {
  final merged = mergeWatchedIntervals(flat);
  var total = 0;
  for (var i = 0; i + 1 < merged.length; i += 2) {
    total += merged[i + 1] - merged[i];
  }
  return total;
}

/// Accumulates the stretches that actually play during one visit, seeded
/// with what earlier visits (or an older build) already credited.
class WatchTracker {
  WatchTracker({
    double seededPercent = 0,
    List<int> seededIntervals = const [],
    int durationSeconds = 0,
  }) : _intervals = mergeWatchedIntervals(
         seededIntervals.isNotEmpty
             ? seededIntervals
             : (seededPercent > 0 && durationSeconds > 0
                   ? [
                       0,
                       (seededPercent.clamp(0.0, 1.0) * durationSeconds)
                           .round(),
                     ]
                   : const <int>[]),
         durationSeconds: durationSeconds,
       ),
       _seededPercent = seededPercent.clamp(0.0, 1.0);

  List<int> _intervals;

  /// The percent credited before this visit. It is a floor: when the
  /// stored percent came from an older build and the duration the player
  /// now reports differs a little, the student never loses credit.
  final double _seededPercent;

  int? _lastPositionSeconds;

  /// The largest step between two position ticks that still counts as
  /// playing. Ticks arrive about once a second; anything bigger is a seek
  /// (or a stall jump) and earns nothing for the jumped-over stretch.
  static const int maxPlayedStepSeconds = 3;

  /// Feeds one player tick. Only a small forward step while playing is
  /// credited; pausing, rewinding and seeking earn nothing.
  void observe(int positionSeconds, {required bool isPlaying}) {
    final last = _lastPositionSeconds;
    _lastPositionSeconds = positionSeconds;
    if (!isPlaying || last == null) return;
    final step = positionSeconds - last;
    if (step <= 0 || step > maxPlayedStepSeconds) return;
    _intervals = mergeWatchedIntervals([..._intervals, last, positionSeconds]);
  }

  /// Credits the whole lecture (the manual "I watched it" path for a link
  /// the app cannot play itself).
  void creditWholeLecture(int durationSeconds) {
    if (durationSeconds <= 0) return;
    _intervals = mergeWatchedIntervals([..._intervals, 0, durationSeconds]);
  }

  List<int> get intervals => List.unmodifiable(_intervals);

  int get watchedSeconds => watchedSecondsOf(_intervals);

  /// Real watched fraction of [durationSeconds], never below the credit
  /// the student arrived with.
  double percent(int durationSeconds) {
    if (durationSeconds <= 0) return _seededPercent;
    final played = watchedSeconds / durationSeconds;
    final best = played > _seededPercent ? played : _seededPercent;
    return best.clamp(0.0, 1.0);
  }
}

/// `mm:ss` (or `h:mm:ss`) for a position in seconds — the resume point as
/// the student reads it on the continue card and under the player.
String positionClockLabel(int totalSeconds) {
  final total = totalSeconds < 0 ? 0 : totalSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
}
