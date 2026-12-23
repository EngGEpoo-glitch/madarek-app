import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/core/providers/auth_provider.dart';
import 'package:madarek/core/providers/lecture_content_provider.dart';
import 'package:madarek/core/providers/lecture_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/grading/data/repositories/mock_grading_repository.dart';
import 'package:madarek/features/grading/presentation/providers/grading_providers.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_content_repository.dart';
import 'package:madarek/features/lecture/presentation/pages/lecture_details_page.dart';
import 'package:madarek/features/teacher/presentation/pages/teacher_dashboard.dart';
import 'package:madarek/shared/models/app_user.dart';
import 'package:madarek/shared/models/lecture.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';

const _teacher = AppUser(id: 'teacher-1', name: 'مدرس', role: UserRole.teacher);
const _student = AppUser(id: 'student-1', name: 'طالب', role: UserRole.student);

const _ownLecture = Lecture(
  id: 'lecture-own',
  title: 'محاضرتي',
  teacherId: 'teacher-1',
  grade: 3,
  sequence: 1,
);
const _otherLecture = Lecture(
  id: 'lecture-other',
  title: 'محاضرة زميلي',
  teacherId: 'teacher-2',
  grade: 3,
  sequence: 1,
);
const _ownQuiz = LectureQuiz(
  id: 'quiz-own',
  lectureId: 'lecture-own',
  teacherId: 'teacher-1',
  title: 'كويز المحاضرة',
  type: QuizType.quiz,
  timeLimitMinutes: 10,
  randomizeQuestions: false,
  totalScore: 5,
  questions: [
    QuizQuestion(
      id: 'q1',
      text: 'سؤال؟',
      type: QuizQuestionType.multipleChoice,
      options: ['أ', 'ب'],
      correctAnswer: 'أ',
      points: 5,
    ),
  ],
);

class _RecordingContentRepository extends MockLectureContentRepository {
  final deletedLectures = <String>[];
  final deletedQuizzes = <String>[];

  @override
  Future<Lecture> getLecture(String lectureId) async => _ownLecture;

  @override
  Future<List<LectureQuiz>> getQuizzes(String lectureId) async => [_ownQuiz];

  @override
  Future<void> deleteLecture(String lectureId) async =>
      deletedLectures.add(lectureId);

  @override
  Future<void> deleteQuiz(String quizId) async => deletedQuizzes.add(quizId);
}

Widget _scoped({
  required Widget home,
  required AppUser user,
  required _RecordingContentRepository repository,
}) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(MockAuthRepository()),
    authControllerProvider.overrideWith(
      (ref) => AuthController(MockAuthRepository())..syncUser(user),
    ),
    lectureContentRepositoryProvider.overrideWithValue(repository),
    gradingRepositoryProvider.overrideWithValue(MockGradingRepository()),
    lecturesProvider.overrideWith((ref) => [_ownLecture, _otherLecture]),
  ],
  child: MaterialApp(
    theme: BorhanTheme.light,
    home: Directionality(textDirection: TextDirection.rtl, child: home),
  ),
);

void main() {
  testWidgets('the owner long-presses a lecture and deletes it by name', (
    tester,
  ) async {
    final repository = _RecordingContentRepository();
    await tester.pumpWidget(
      _scoped(
        home: const TeacherDashboard(),
        user: _teacher,
        repository: repository,
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('محاضرتي'),
      300,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.text('محاضرتي'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('owner-action-open')), findsOneWidget);
    expect(find.byKey(const Key('owner-action-edit')), findsOneWidget);
    expect(find.byKey(const Key('owner-action-delete')), findsOneWidget);

    await tester.tap(find.byKey(const Key('owner-action-delete')));
    await tester.pumpAndSettle();
    // The unified delete bottom sheet, with the approved wording.
    expect(find.text('متأكد إنك عايز تحذف؟'), findsOneWidget);
    expect(
      find.textContaining('هتحذف محاضرتي نهائيًا، ومش هتقدر ترجّعه بعد كده'),
      findsOneWidget,
    );
    expect(find.text('أيوه احذف'), findsOneWidget);
    expect(
      find.textContaining('ستختفي المحاضرة من عند الطلاب'),
      findsOneWidget,
    );
    expect(
      find.textContaining('تقدم الطلاب فيها ونتائج اختباراتها'),
      findsOneWidget,
    );
    expect(find.textContaining('نقاط XP'), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm-delete')));
    await tester.pumpAndSettle();
    expect(repository.deletedLectures, ['lecture-own']);
  });

  testWidgets('cancelling the confirmation deletes nothing', (tester) async {
    final repository = _RecordingContentRepository();
    await tester.pumpWidget(
      _scoped(
        home: const TeacherDashboard(),
        user: _teacher,
        repository: repository,
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('محاضرتي'),
      300,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.text('محاضرتي'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('owner-action-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cancel-delete')));
    await tester.pumpAndSettle();
    expect(repository.deletedLectures, isEmpty);
  });

  testWidgets("another teacher's lecture is not on the dashboard to delete", (
    tester,
  ) async {
    final repository = _RecordingContentRepository();
    await tester.pumpWidget(
      _scoped(
        home: const TeacherDashboard(),
        user: _teacher,
        repository: repository,
      ),
    );
    await tester.pumpAndSettle();

    // The dashboard lists the signed-in teacher's own lectures only, so a
    // colleague's lecture is not there to long-press at all; the card also
    // checks the owner id, and the rules refuse a non-owner delete.
    expect(find.text('محاضرة زميلي'), findsNothing);
    expect(find.byKey(const Key('owner-action-delete')), findsNothing);
    expect(repository.deletedLectures, isEmpty);
  });

  testWidgets('the owner long-presses a quiz and deletes it by name', (
    tester,
  ) async {
    final repository = _RecordingContentRepository();
    await tester.pumpWidget(
      _scoped(
        home: const LectureDetailsPage(lectureId: 'lecture-own'),
        user: _teacher,
        repository: repository,
      ),
    );
    await tester.pumpAndSettle();

    final quizTitle = find.text('كويز المحاضرة');
    await tester.scrollUntilVisible(
      quizTitle,
      200,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.longPress(quizTitle);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('owner-action-delete')), findsOneWidget);

    await tester.tap(find.byKey(const Key('owner-action-delete')));
    await tester.pumpAndSettle();
    expect(find.text('حذف «كويز المحاضرة»؟'), findsOneWidget);
    expect(find.textContaining('نتائج الطلاب في هذا الاختبار'), findsOneWidget);
    expect(find.textContaining('نقاط XP'), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm-delete')));
    await tester.pumpAndSettle();
    expect(repository.deletedQuizzes, ['quiz-own']);
  });

  testWidgets('a student long-pressing a quiz gets no menu', (tester) async {
    final repository = _RecordingContentRepository();
    await tester.pumpWidget(
      _scoped(
        home: const LectureDetailsPage(lectureId: 'lecture-own'),
        user: _student,
        repository: repository,
      ),
    );
    await tester.pumpAndSettle();

    final quizTitle = find.text('كويز المحاضرة');
    await tester.scrollUntilVisible(
      quizTitle,
      200,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.longPress(quizTitle);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('owner-action-delete')), findsNothing);
    expect(repository.deletedQuizzes, isEmpty);
  });
}
