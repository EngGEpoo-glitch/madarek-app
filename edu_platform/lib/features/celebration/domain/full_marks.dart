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
