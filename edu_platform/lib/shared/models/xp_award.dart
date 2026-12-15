import 'lecture_quiz.dart';

/// The XP the app awards, in one place.
///
/// firestore.rules holds the same numbers: an award document must be worth
/// exactly the value for its source, so a client cannot choose its own number.
abstract final class XpValues {
  /// Finishing a lecture video (the same 80٪ that unlocks the next lecture).
  static const int lectureCompleted = 10;

  /// Handing in a practice quiz earns nothing: it can be retaken as often as
  /// the student likes, so points from it would inflate the standings without
  /// any work behind them.
  static const int practiceQuiz = 0;

  /// Handing in homework.
  static const int homework = 20;

  /// Handing in an exam.
  static const int exam = 30;

  /// Points that make up one level.
  static const int xpPerLevel = 100;

  /// The points an assessment is worth, or zero when it is worth nothing. A
  /// zero never becomes an award document: the app skips the write instead.
  static int forQuizType(QuizType type) => switch (type) {
    QuizType.quiz => practiceQuiz,
    QuizType.homework => homework,
    QuizType.exam => exam,
  };
}

/// "10 نقاط خبرة" but "15 نقطة خبرة": Arabic counts 3..10 with the plural and
/// 11 and up with the singular.
String xpPointsLabel(int points) =>
    points >= 3 && points <= 10 ? '$points نقاط خبرة' : '$points نقطة خبرة';

enum XpSource { lecture, quiz }

XpSource? xpSourceFromString(String? value) => switch (value) {
  'lecture' => XpSource.lecture,
  'quiz' => XpSource.quiz,
  _ => null,
};

/// One award of XP: a finished lecture, or a handed-in assessment.
///
/// Awards are immutable and the document id is derived from the source, so the
/// same lecture or the same submission can only ever produce one document. That
/// is what makes the points idempotent: a second attempt writes to an id that
/// already exists, and firestore.rules refuses to update an award.
class XpAward {
  const XpAward({
    required this.id,
    required this.source,
    required this.sourceId,
    required this.points,
  });

  factory XpAward.fromMap(String id, Map<String, dynamic> data) => XpAward(
    id: id,
    source: xpSourceFromString(data['source'] as String?) ?? XpSource.lecture,
    sourceId: data['sourceId'] as String? ?? '',
    points: (data['points'] as num?)?.toInt() ?? 0,
  );

  static String lectureAwardId(String lectureId) => 'lecture_$lectureId';

  static String quizAwardId(String submissionId) => 'quiz_$submissionId';

  final String id;
  final XpSource source;

  /// The lecture id, or the submission id for an assessment.
  final String sourceId;
  final int points;
}

/// A student's XP, summed from their award documents.
class XpSummary {
  const XpSummary({
    required this.total,
    this.lectureAwards = 0,
    this.quizAwards = 0,
  });

  factory XpSummary.fromAwards(Iterable<XpAward> awards) {
    var total = 0;
    var lectures = 0;
    var quizzes = 0;
    for (final award in awards) {
      total += award.points;
      if (award.source == XpSource.lecture) {
        lectures++;
      } else {
        quizzes++;
      }
    }
    return XpSummary(
      total: total,
      lectureAwards: lectures,
      quizAwards: quizzes,
    );
  }

  static const empty = XpSummary(total: 0);

  final int total;
  final int lectureAwards;
  final int quizAwards;

  /// Levels start at 1, so a student with no XP is at level 1 with a full level
  /// still to earn.
  int get level => total ~/ XpValues.xpPerLevel + 1;

  int get xpIntoLevel => total % XpValues.xpPerLevel;

  int get xpToNextLevel => XpValues.xpPerLevel - xpIntoLevel;

  double get levelProgress => xpIntoLevel / XpValues.xpPerLevel;
}
