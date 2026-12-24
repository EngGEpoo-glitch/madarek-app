import '../../../shared/models/lecture.dart';
import '../../../shared/models/lecture_progress.dart';
import 'lecture_gate.dart';

/// A lecture's state in the student's list: خلصت / دورك / مقفولة. Each
/// lecture is its own numbered unit — no continuous line between them —
/// and progression is sequential: a lecture opens only when the one
/// before it is finished by Yousef's rule (more than 70% in its quiz, or
/// 80% watched when it has no quiz). This reads the existing gate; it
/// changes no unlock rule.
enum LectureListState { done, current, locked }

class LectureListEntry {
  const LectureListEntry({
    required this.lecture,
    required this.number,
    required this.state,
    required this.subtitle,
    required this.watchedPercent,
    this.lastPositionSeconds = 0,
    this.durationSeconds = 0,
  });

  final Lecture lecture;

  /// 1-based number shown on the unit.
  final int number;
  final LectureListState state;
  final String subtitle;

  /// Real watched fraction (played stretches), for the bar and percent.
  final double watchedPercent;

  /// The resume point, shown as a time beside the percent — a separate
  /// number, since seeking moves this one without moving the percent.
  final int lastPositionSeconds;
  final int durationSeconds;

  bool get isOpen => state != LectureListState.locked;
}

/// A lecture counts as finished when its own gate is satisfied: past 70%
/// in its quiz when it has one, otherwise 80% watched (or completed).
bool lectureFinished({
  required Lecture lecture,
  required LectureProgress? progress,
  required bool quizGatePassed,
}) {
  // With a quiz, the quiz outranks the video: finishing the video alone
  // does not finish the lecture.
  if (lecture.hasQuiz) return quizGatePassed;
  if (progress?.completed ?? false) return true;
  return quizUnlocked(progress?.watchedPercent ?? 0);
}

List<LectureListEntry> lectureListEntries({
  required List<Lecture> lectures,
  required Map<String, LectureProgress> progress,
  required Set<String> passedGateLectureIds,
}) {
  final entries = <LectureListEntry>[];
  var currentTaken = false;

  for (var i = 0; i < lectures.length; i++) {
    final lecture = lectures[i];
    final own = progress[lecture.id];
    final watched = (own?.watchedPercent ?? 0).clamp(0.0, 1.0);
    final finished = lectureFinished(
      lecture: lecture,
      progress: own,
      quizGatePassed: passedGateLectureIds.contains(lecture.id),
    );

    // Sequential: the previous lecture must be finished first.
    final previous = i == 0 ? null : lectures[i - 1];
    final gate = nextLectureGate(
      isFirst: i == 0,
      previousHasQuiz: previous?.hasQuiz ?? false,
      previousWatchedPercent: previous == null
          ? 0
          : progress[previous.id]?.watchedPercent ?? 0,
      previousQuizPassed:
          previous != null && passedGateLectureIds.contains(previous.id),
    );
    final unlocked = gate == NextLectureGate.open;

    final LectureListState state;
    final String subtitle;
    if (finished) {
      state = LectureListState.done;
      subtitle = 'الصف ${lecture.grade} • خلصتها — تقدر تراجعها أي وقت';
    } else if (!unlocked) {
      state = LectureListState.locked;
      subtitle = gate == NextLectureGate.passPreviousQuiz
          ? 'مقفولة — اخلص المحاضرة اللي قبلي الأول: هات أكتر من 70٪ في كويزها'
          : 'مقفولة — اخلص المحاضرة اللي قبلي الأول: أكمل 80٪ من فيديوها';
    } else if (!currentTaken) {
      state = LectureListState.current;
      currentTaken = true;
      subtitle = watched > 0
          ? 'الصف ${lecture.grade} • شاهدت ${(watched * 100).round()}٪ — كمّل من حيث وقفت'
          : 'الصف ${lecture.grade} • دي محاضرتك دلوقتي، ابدأ منها';
    } else {
      // Open but not the current one (only possible with out-of-order
      // progress already in the data): still the student's turn to take.
      state = LectureListState.current;
      subtitle = 'الصف ${lecture.grade} • مفتوحة ليك';
    }

    entries.add(
      LectureListEntry(
        lecture: lecture,
        number: i + 1,
        state: state,
        subtitle: subtitle,
        watchedPercent: watched,
        lastPositionSeconds: own?.lastPositionSeconds ?? 0,
        durationSeconds: own?.durationSeconds ?? 0,
      ),
    );
  }
  return entries;
}
