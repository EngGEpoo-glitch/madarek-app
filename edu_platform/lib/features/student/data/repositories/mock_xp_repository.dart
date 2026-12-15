import '../../../../shared/models/lecture_quiz.dart';
import '../../../../shared/models/xp_award.dart';
import '../../domain/repositories/xp_repository.dart';

/// In-memory XP with the same one-award-per-source rule as Firestore, so widget
/// tests and mock mode see the same behaviour as the real repository.
class MockXpRepository implements XpRepository {
  MockXpRepository({List<XpAward> initialAwards = _demoAwards})
    : _awards = {for (final award in initialAwards) award.id: award};

  static const _demoAwards = [
    XpAward(
      id: 'lecture_lecture-001',
      source: XpSource.lecture,
      sourceId: 'lecture-001',
      points: XpValues.lectureCompleted,
    ),
    XpAward(
      id: 'lecture_lecture-002',
      source: XpSource.lecture,
      sourceId: 'lecture-002',
      points: XpValues.lectureCompleted,
    ),
    XpAward(
      id: 'quiz_demo-submission',
      source: XpSource.quiz,
      sourceId: 'demo-submission',
      points: XpValues.practiceQuiz,
    ),
  ];

  final Map<String, XpAward> _awards;

  @override
  Future<XpSummary> getStudentXp() async => XpSummary.fromAwards(_awards.values);

  @override
  Future<XpAward?> awardForLecture(String lectureId) async => _add(
    XpAward(
      id: XpAward.lectureAwardId(lectureId),
      source: XpSource.lecture,
      sourceId: lectureId,
      points: XpValues.lectureCompleted,
    ),
  );

  @override
  Future<XpAward?> awardForQuiz({
    required String quizId,
    required QuizType quizType,
    required String submissionId,
  }) async {
    // Practice earns nothing, exactly as the real repository does.
    if (quizType == QuizType.quiz) return null;
    return _add(
      XpAward(
        id: XpAward.quizAwardId(submissionId),
        source: XpSource.quiz,
        sourceId: submissionId,
        points: XpValues.forQuizType(quizType),
      ),
    );
  }

  XpAward? _add(XpAward award) {
    if (_awards.containsKey(award.id)) return null;
    _awards[award.id] = award;
    return award;
  }
}
