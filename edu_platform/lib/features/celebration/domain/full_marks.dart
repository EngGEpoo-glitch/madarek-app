import '../../../../shared/models/quiz_result.dart';

/// Whether a handed-in assessment earned the full mark.
///
/// An ungraded result cannot be a perfect one: an exam or a homework is marked
/// by the teacher later, so a null score is a "not yet", never a full mark.
bool earnedFullMarks({required int? score, required int totalScore}) {
  final earned = score;
  if (earned == null || totalScore <= 0) return false;
  // A mark can never be above the total, but the celebration should not depend
  // on that, so anything at or over the full mark counts as full.
  return earned >= totalScore;
}

/// What the full-marks celebration says: the mark, and the XP it paid.
class FullMarksAward {
  const FullMarksAward({
    required this.score,
    required this.totalScore,
    this.points,
  });

  /// The award for a handed-in result, or null when it is not a full mark.
  static FullMarksAward? from({
    required int? score,
    required int totalScore,
    int? points,
  }) {
    if (!earnedFullMarks(score: score, totalScore: totalScore)) return null;
    return FullMarksAward(
      score: score!,
      totalScore: totalScore,
      points: points,
    );
  }

  final int score;
  final int totalScore;

  /// The XP this hand-in paid, when the app awarded it.
  final int? points;

  /// "10 من 10": a slash between two numbers reads the wrong way round in
  /// Arabic, so the mark is always said with "من".
  String get markLabel => '$score من $totalScore';
}

/// The newest graded result that earned the full mark and that the student has
/// not been celebrated for yet.
///
/// This is what closes the gap between handing in and being graded: an exam is
/// marked days later, so the full mark shows up on the results screen instead of
/// at submit time, and it should still be worth a moment.
QuizResult? firstUnseenFullMark(
  Iterable<QuizResult> results,
  Set<String> seenIds,
) {
  final candidates =
      results
          .where(
            (result) =>
                !seenIds.contains(result.id) &&
                earnedFullMarks(
                  score: result.score,
                  totalScore: result.totalScore,
                ),
          )
          .toList()
        ..sort((left, right) {
          final leftDate = left.submittedAt;
          final rightDate = right.submittedAt;
          if (leftDate == null && rightDate == null) return 0;
          if (leftDate == null) return 1;
          if (rightDate == null) return -1;
          return rightDate.compareTo(leftDate);
        });
  return candidates.isEmpty ? null : candidates.first;
}
