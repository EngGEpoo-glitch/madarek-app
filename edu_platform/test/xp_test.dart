import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:madarek/app.dart';
import 'package:madarek/core/providers/lecture_content_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_content_repository.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_repository.dart';
import 'package:madarek/features/student/data/repositories/mock_student_repository.dart';
import 'package:madarek/features/student/data/repositories/mock_xp_repository.dart';
import 'package:madarek/features/student/domain/repositories/xp_repository.dart';
import 'package:madarek/features/student/presentation/providers/student_providers.dart';
import 'package:madarek/features/student/presentation/providers/xp_providers.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';
import 'package:madarek/shared/models/xp_award.dart';

/// The same numbers firestore.rules enforces for an xpAwards document.
void main() {
  test('XP values match the table the rules enforce', () {
    expect(XpValues.lectureCompleted, 10);
    expect(XpValues.forQuizType(QuizType.quiz), 0);
    expect(XpValues.forQuizType(QuizType.homework), 20);
    expect(XpValues.forQuizType(QuizType.exam), 30);
    expect(XpValues.xpPerLevel, 100);
  });

  test('Awards sum into a total, a level and progress to the next level', () {
    final summary = XpSummary.fromAwards(const [
      XpAward(
        id: 'lecture_a',
        source: XpSource.lecture,
        sourceId: 'a',
        points: 10,
      ),
      XpAward(
        id: 'lecture_b',
        source: XpSource.lecture,
        sourceId: 'b',
        points: 10,
      ),
      XpAward(id: 'quiz_s', source: XpSource.quiz, sourceId: 's', points: 30),
    ]);

    expect(summary.total, 50);
    expect(summary.lectureAwards, 2);
    expect(summary.quizAwards, 1);
    expect(summary.level, 1);
    expect(summary.xpToNextLevel, 50);
    expect(summary.levelProgress, 0.5);

    final levelTwo = XpSummary.fromAwards(const [
      XpAward(
        id: 'lecture_a',
        source: XpSource.lecture,
        sourceId: 'a',
        points: 10,
      ),
      XpAward(id: 'quiz_s', source: XpSource.quiz, sourceId: 's', points: 30),
      XpAward(
        id: 'quiz_t',
        source: XpSource.quiz,
        sourceId: 't',
        points: 30,
      ),
      XpAward(
        id: 'quiz_u',
        source: XpSource.quiz,
        sourceId: 'u',
        points: 30,
      ),
      XpAward(
        id: 'lecture_v',
        source: XpSource.lecture,
        sourceId: 'v',
        points: 20,
      ),
    ]);

    expect(levelTwo.total, 120);
    expect(levelTwo.level, 2);
    expect(levelTwo.xpIntoLevel, 20);
    expect(levelTwo.xpToNextLevel, 80);
    expect(XpSummary.empty.total, 0);
    expect(XpSummary.empty.level, 1);
  });

  test('XP points read naturally in Arabic', () {
    expect(xpPointsLabel(10), '10 نقاط خبرة');
    expect(xpPointsLabel(15), '15 نقطة خبرة');
    expect(xpPointsLabel(30), '30 نقطة خبرة');
  });

  test('An award id is derived from the source it pays for', () {
    expect(XpAward.lectureAwardId('lecture-1'), 'lecture_lecture-1');
    expect(XpAward.quizAwardId('submission-1'), 'quiz_submission-1');
  });

  test('Finishing the same lecture twice is counted once', () async {
    final repository = MockXpRepository(initialAwards: const []);

    final first = await repository.awardForLecture('lecture-1');
    final second = await repository.awardForLecture('lecture-1');

    expect(first?.points, XpValues.lectureCompleted);
    expect(second, isNull);
    expect(
      (await repository.getStudentXp()).total,
      XpValues.lectureCompleted,
    );
  });

  test('Handing in the same submission twice is counted once', () async {
    final repository = MockXpRepository(initialAwards: const []);

    final first = await repository.awardForQuiz(
      quizId: 'quiz-1',
      quizType: QuizType.exam,
      submissionId: 'submission-1',
    );
    final second = await repository.awardForQuiz(
      quizId: 'quiz-1',
      quizType: QuizType.exam,
      submissionId: 'submission-1',
    );

    expect(first?.points, XpValues.exam);
    expect(second, isNull);
    expect((await repository.getStudentXp()).total, XpValues.exam);
  });

  test('A practice attempt earns no XP and writes no award', () async {
    final repository = MockXpRepository();
    final before = await repository.getStudentXp();

    final award = await repository.awardForQuiz(
      quizId: 'quiz-1',
      quizType: QuizType.quiz,
      submissionId: 'submission-practice-1',
    );

    expect(award, isNull);
    final after = await repository.getStudentXp();
    expect(after.total, before.total);
    expect(after.quizAwards, before.quizAwards);
  });

  testWidgets('The student dashboard shows the XP total and level', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(MockAuthRepository()),
          lectureRepositoryProvider.overrideWithValue(MockLectureRepository()),
          lectureContentRepositoryProvider.overrideWithValue(
            MockLectureContentRepository(),
          ),
          studentRepositoryProvider.overrideWithValue(MockStudentRepository()),
          xpRepositoryProvider.overrideWithValue(
            _FixedXpRepository(
              const XpSummary(total: 45, lectureAwards: 3, quizAwards: 1),
            ),
          ),
        ],
        child: const MadarekApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'student-001');
    await tester.enterText(find.byType(TextField).last, 'test-password');
    await tester.tap(find.text('دخول'));
    await tester.pumpAndSettle();

    expect(find.text('نقاط الخبرة'), findsOneWidget);
    expect(find.text('45 نقطة'), findsOneWidget);
    expect(find.text('المستوى 1'), findsOneWidget);
    expect(find.textContaining('باقي 55 نقطة'), findsOneWidget);
  });
}

class _FixedXpRepository implements XpRepository {
  _FixedXpRepository(this.summary);

  final XpSummary summary;

  @override
  Future<XpSummary> getStudentXp() async => summary;

  @override
  Future<XpAward?> awardForLecture(String lectureId) async => null;

  @override
  Future<XpAward?> awardForQuiz({
    required String quizId,
    required QuizType quizType,
    required String submissionId,
  }) async => null;
}
