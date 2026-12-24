// Real watched time vs the resume point: seeking earns nothing,
// re-watching earns nothing twice, the quiz gate opens at 80% really
// watched and attendance at 90%, and legacy progress (percent only, no
// intervals) keeps whatever it had already opened.
import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/features/attendance/domain/attendance.dart';
import 'package:madarek/features/lecture/domain/lecture_gate.dart';
import 'package:madarek/features/lecture/domain/watch_progress.dart';

void _play(WatchTracker tracker, int from, int to) {
  for (var second = from; second <= to; second++) {
    tracker.observe(second, isPlaying: true);
  }
}

void main() {
  group('real watched stretches', () {
    test('playing in order credits the played stretch', () {
      final tracker = WatchTracker();
      _play(tracker, 0, 100);
      expect(tracker.watchedSeconds, 100);
      expect(tracker.percent(1000), closeTo(0.1, 0.001));
      expect(tracker.intervals, [0, 100]);
    });

    test('seeking forward earns nothing for the jumped stretch', () {
      final tracker = WatchTracker();
      _play(tracker, 0, 10);
      tracker.observe(900, isPlaying: true); // seek to near the end
      _play(tracker, 901, 910);
      expect(tracker.watchedSeconds, 20);
      expect(tracker.percent(1000), closeTo(0.02, 0.001));
      expect(quizUnlocked(tracker.percent(1000)), isFalse);
      expect(canRecordAttendance(tracker.percent(1000)), isFalse);
    });

    test('rewatching the same stretch earns nothing twice', () {
      final tracker = WatchTracker();
      _play(tracker, 0, 100);
      tracker.observe(0, isPlaying: true); // rewind
      _play(tracker, 1, 100);
      expect(tracker.watchedSeconds, 100);
    });

    test('pausing earns nothing, resuming continues the stretch', () {
      final tracker = WatchTracker();
      _play(tracker, 0, 50);
      for (var i = 0; i < 30; i++) {
        tracker.observe(50, isPlaying: false);
      }
      _play(tracker, 51, 60);
      expect(tracker.watchedSeconds, 60);
    });

    test('separate stretches add up across a seek', () {
      final tracker = WatchTracker();
      _play(tracker, 0, 400);
      tracker.observe(600, isPlaying: true);
      _play(tracker, 601, 1000);
      // 400 + 400 of 1000 = 80% really watched: quiz opens, attendance not.
      expect(tracker.percent(1000), closeTo(0.8, 0.001));
      expect(quizUnlocked(tracker.percent(1000)), isTrue);
      expect(canRecordAttendance(tracker.percent(1000)), isFalse);
    });

    test('90% really watched opens attendance', () {
      final tracker = WatchTracker();
      _play(tracker, 0, 900);
      expect(canRecordAttendance(tracker.percent(1000)), isTrue);
      expect(attendanceWatchGate, 0.90);
    });

    test('stored intervals seed the next visit without double counting', () {
      final first = WatchTracker();
      _play(first, 0, 500);
      final second = WatchTracker(
        seededPercent: first.percent(1000),
        seededIntervals: first.intervals,
        durationSeconds: 1000,
      );
      _play(second, 250, 750); // half rewatch, half new
      expect(second.watchedSeconds, 750);
      expect(second.percent(1000), closeTo(0.75, 0.001));
    });
  });

  group('legacy progress without intervals', () {
    test('old percent is credited as watched from the start', () {
      final tracker = WatchTracker(seededPercent: 0.95, durationSeconds: 1000);
      expect(tracker.percent(1000), closeTo(0.95, 0.001));
      expect(quizUnlocked(tracker.percent(1000)), isTrue);
      expect(canRecordAttendance(tracker.percent(1000)), isTrue);
      // Watching the tail completes it; rewatching the head adds nothing.
      _play(tracker, 950, 1000);
      expect(tracker.percent(1000), closeTo(1.0, 0.001));
    });

    test('legacy credit is a floor even if the duration shifts', () {
      final tracker = WatchTracker(seededPercent: 0.85, durationSeconds: 1000);
      expect(tracker.percent(1100), greaterThanOrEqualTo(0.85));
      expect(quizUnlocked(tracker.percent(1100)), isTrue);
    });
  });

  group('resume point', () {
    test('resumes exactly where the student stopped', () {
      expect(
        resumePositionSeconds(lastPositionSeconds: 960, durationSeconds: 3600),
        960,
      );
      expect(positionClockLabel(960), '16:00');
    });

    test('stopping inside the last five seconds resets the resume', () {
      expect(
        resumePositionSeconds(lastPositionSeconds: 3595, durationSeconds: 3600),
        0,
      );
      expect(
        resumePositionSeconds(lastPositionSeconds: 3594, durationSeconds: 3600),
        3594,
      );
      expect(
        resumePositionSeconds(lastPositionSeconds: 3600, durationSeconds: 3600),
        0,
      );
    });

    test('unknown duration keeps the saved position', () {
      expect(
        resumePositionSeconds(lastPositionSeconds: 300, durationSeconds: 0),
        300,
      );
      expect(
        resumePositionSeconds(lastPositionSeconds: 0, durationSeconds: 600),
        0,
      );
    });
  });

  group('interval merging', () {
    test('merges overlaps and tick gaps, drops malformed pairs', () {
      expect(mergeWatchedIntervals([0, 100, 102, 200, 300, 250, -5, 10]), [
        0,
        200,
      ]);
      expect(mergeWatchedIntervals([0, 5000], durationSeconds: 1000), [
        0,
        1000,
      ]);
      expect(watchedSecondsOf([0, 100, 200, 350]), 250);
    });

    test('caps the stretch count by merging smallest gaps', () {
      final flat = <int>[];
      for (var i = 0; i < 200; i++) {
        flat.addAll([i * 100, i * 100 + 10]);
      }
      final merged = mergeWatchedIntervals(flat);
      expect(merged.length, lessThanOrEqualTo(maxWatchedIntervals * 2));
    });
  });
}
