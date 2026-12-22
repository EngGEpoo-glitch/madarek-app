// Editing a lecture and a quiz after creating them (batch 4): the owning
// teacher renames the lecture and replaces its video and file links with
// the grade locked, and edits a quiz's title, clock, shuffling, questions,
// answers and points behind a clear warning when students have already
// handed it in. Everybody here is invented.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:madarek/core/providers/auth_provider.dart';
import 'package:madarek/core/providers/lecture_content_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/router/route_guard.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_content_repository.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_repository.dart';
import 'package:madarek/features/lecture/presentation/pages/create_quiz_page.dart';
import 'package:madarek/features/lecture/presentation/pages/lecture_details_page.dart';
import 'package:madarek/shared/models/app_user.dart';
import 'package:madarek/shared/models/lecture.dart';
import 'package:madarek/shared/models/lecture_file.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';

const _teacher = AppUser(
  id: 'teacher-001',
  name: 'مدرس',
  role: UserRole.teacher,
);
const _student = AppUser(
  id: 'student-001',
  name: 'طالب',
  role: UserRole.student,
);

LectureQuiz _quiz() => const LectureQuiz(
  id: 'quiz-1',
  lectureId: 'lecture-1',
  teacherId: 'teacher-001',
  title: 'كويز الخلية',
  type: QuizType.exam,
  timeLimitMinutes: 20,
  randomizeQuestions: false,
  totalScore: 5,
  locked: true,
  version: 1,
  questions: [
    QuizQuestion(
      id: 'q1',
      text: 'ما وحدة بناء الكائن الحي؟',
      type: QuizQuestionType.multipleChoice,
      options: ['الخلية', 'النسيج'],
      correctAnswer: 'الخلية',
      points: 5,
    ),
  ],
);

class _EditRepository extends MockLectureContentRepository {
  String? lectureTitle;
  String? lectureVideoUrl;
  String? updatedFileId;
  String? deletedFileId;
  String? quizTitle;
  int? quizMinutes;
  bool? quizRandomize;
  List<QuizQuestion>? quizQuestions;
  bool? quizPreventBack;

  @override
  Future<Lecture> getLecture(String lectureId) async => const Lecture(
    id: 'lecture-1',
    title: 'مقدمة في الأحياء',
    teacherId: 'teacher-001',
    grade: 3,
    sequence: 1,
    videoUrl: 'https://example.com/video.m3u8',
    hasQuiz: true,
  );

  @override
  Future<List<LectureFile>> getFiles(String lectureId) async => const [
    LectureFile(
      id: 'file-1',
      name: 'ملخص المحاضرة',
      size: 0,
      url: 'https://drive.google.com/file/d/abc/view',
    ),
  ];

  @override
  Future<List<LectureQuiz>> getQuizzes(String lectureId) async => [_quiz()];

  @override
  Future<QuizForEdit> getQuizForEdit(String quizId) async =>
      QuizForEdit(quiz: _quiz(), hasSubmissions: true);

  @override
  Future<void> updateLecture({
    required String lectureId,
    required String title,
    required String videoUrl,
  }) async {
    lectureTitle = title;
    lectureVideoUrl = videoUrl;
  }

  @override
  Future<void> updateFileLink({
    required String lectureId,
    required String fileId,
    required String name,
    required String url,
  }) async => updatedFileId = fileId;

  @override
  Future<void> deleteFileLink({
    required String lectureId,
    required String fileId,
  }) async => deletedFileId = fileId;

  @override
  Future<LectureQuiz> updateQuiz({
    required String quizId,
    required String title,
    required int timeLimitMinutes,
    required bool randomizeQuestions,
    required List<QuizQuestion> questions,
    int? perQuestionSeconds,
    DateTime? dueAt,
    int? maxAttempts,
    bool? preventBack,
  }) async {
    quizTitle = title;
    quizMinutes = timeLimitMinutes;
    quizRandomize = randomizeQuestions;
    quizQuestions = questions;
    quizPreventBack = preventBack;
    return _quiz();
  }
}

Widget _app(_EditRepository repository, Widget home, ThemeMode mode) =>
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(MockAuthRepository()),
        lectureRepositoryProvider.overrideWithValue(MockLectureRepository()),
        lectureContentRepositoryProvider.overrideWithValue(repository),
        authControllerProvider.overrideWith(
          (ref) => AuthController(MockAuthRepository())..syncUser(_teacher),
        ),
      ],
      child: MaterialApp.router(
        theme: BorhanTheme.light,
        darkTheme: BorhanTheme.dark,
        themeMode: mode,
        debugShowCheckedModeBanner: false,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        routerConfig: GoRouter(
          routes: [
            GoRoute(path: '/', builder: (context, state) => home),
            GoRoute(
              path: '/lectures/:lectureId/quizzes/:quizId/edit',
              builder: (context, state) =>
                  const Scaffold(body: Center(child: Text('شاشة التعديل'))),
            ),
          ],
        ),
      ),
    );

Future<void> _loadCairo() async {
  final loader = FontLoader('Cairo');
  for (final weight in [
    'Cairo-Regular',
    'Cairo-SemiBold',
    'Cairo-Bold',
    'Cairo-ExtraBold',
    'Cairo-Black',
  ]) {
    loader.addFont(rootBundle.load('assets/fonts/$weight.ttf'));
  }
  await loader.load();
  final icons = File(
    '${Platform.environment['FLUTTER_ROOT'] ?? '/tmp/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons')
      ..addFont(Future.value(icons.readAsBytesSync().buffer.asByteData()));
    await iconLoader.load();
  }
}

void main() {
  test('only a teacher may open the quiz editor route', () {
    expect(
      routeRedirect(user: _student, location: '/lectures/l1/quizzes/q1/edit'),
      '/student',
    );
    expect(
      routeRedirect(user: _teacher, location: '/lectures/l1/quizzes/q1/edit'),
      isNull,
    );
  });

  testWidgets('editing a handed-in quiz warns, then saves every field', (
    tester,
  ) async {
    final repository = _EditRepository();
    await tester.pumpWidget(
      _app(
        repository,
        const CreateQuizPage(lectureId: 'lecture-1', quizId: 'quiz-1'),
        ThemeMode.light,
      ),
    );
    await tester.pumpAndSettle();
    // The type card makes the form taller than one screen; a tall
    // viewport builds all of it.
    tester.view.physicalSize = const Size(1440, 7200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();

    expect(find.text('تعديل الاختبار'), findsOneWidget);
    expect(
      find.byKey(const Key('quiz-edit-submissions-warning')),
      findsOneWidget,
    );
    expect(find.textContaining('فيه طلاب سلّموا'), findsOneWidget);
    expect(find.textContaining('أكتر من 70٪'), findsOneWidget);
    expect(find.text('النوع (مقفول)'), findsOneWidget);
    expect(find.text('امتحان'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'كويز الخلية'),
      'كويز الخلية المعدّل',
    );
    await tester.enterText(find.widgetWithText(TextField, '20'), '30');
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(TextField, '5'));
    await tester.enterText(find.widgetWithText(TextField, '5'), '10');
    await tester.ensureVisible(find.text('حفظ التعديل'));
    await tester.tap(find.text('حفظ التعديل'));
    await tester.pumpAndSettle();

    expect(repository.quizTitle, 'كويز الخلية المعدّل');
    expect(repository.quizMinutes, 30);
    expect(repository.quizRandomize, isTrue);
    // An exam written before منع الرجوع existed defaults to no going back.
    expect(repository.quizPreventBack, isTrue);
    expect(repository.quizQuestions!.single.id, 'q1');
    expect(repository.quizQuestions!.single.points, 10);
    expect(repository.quizQuestions!.single.correctAnswer, 'الخلية');
  });

  testWidgets('teacher edits lecture title and files, grade stays locked', (
    tester,
  ) async {
    final repository = _EditRepository();
    await tester.pumpWidget(
      _app(
        repository,
        const LectureDetailsPage(lectureId: 'lecture-1'),
        ThemeMode.light,
      ),
    );
    await tester.pumpAndSettle();

    final gradeField = tester.widget<TextFormField>(
      find.byKey(const Key('lecture-grade-field')),
    );
    expect(gradeField.enabled, isFalse);
    expect(find.textContaining('الصف ما بيتغيّرش'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('lecture-title-field')),
      'الأحياء: الخلية',
    );
    await tester.ensureVisible(find.text('حفظ تعديل المحاضرة'));
    await tester.tap(find.text('حفظ تعديل المحاضرة'));
    await tester.pumpAndSettle();
    expect(repository.lectureTitle, 'الأحياء: الخلية');
    expect(repository.lectureVideoUrl, 'https://example.com/video.m3u8');

    // The quiz list sits below the video card; its edit mark is the way in.
    for (
      var attempt = 0;
      attempt < 6 &&
          find.byKey(const Key('edit-quiz-quiz-1')).evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -320));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('edit-quiz-quiz-1')), findsOneWidget);

    await tester.tap(find.text('الملفات'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('edit-file-file-1')));
    await tester.pumpAndSettle();
    expect(find.text('تعديل لينك ملف'), findsOneWidget);
    await tester.tap(find.text('حفظ التعديل'));
    await tester.pumpAndSettle();
    expect(repository.updatedFileId, 'file-1');

    await tester.tap(find.byKey(const Key('delete-file-file-1')));
    await tester.pumpAndSettle();
    expect(find.text('حذف لينك الملف؟'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
    await tester.pumpAndSettle();
    expect(repository.deletedFileId, 'file-1');
  });

  for (final (suffix, mode) in [
    ('light', ThemeMode.light),
    ('dark', ThemeMode.dark),
  ]) {
    testWidgets('goldens: edit lecture and quiz, $suffix', (tester) async {
      await _loadCairo();
      tester.view.physicalSize = const Size(1080, 2160);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _app(
          _EditRepository(),
          const LectureDetailsPage(lectureId: 'lecture-1'),
          mode,
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/16_edit_lecture_$suffix.png'),
      );

      await tester.pumpWidget(
        _app(
          _EditRepository(),
          const CreateQuizPage(lectureId: 'lecture-1', quizId: 'quiz-1'),
          mode,
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/17_edit_quiz_$suffix.png'),
      );
    });
  }
}
