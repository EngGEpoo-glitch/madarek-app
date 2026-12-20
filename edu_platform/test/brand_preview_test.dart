// Previews of the existing screens in the approved identity, light and dark.
//
// These are renders produced by the widget test runner with mock repositories:
// no Firebase, no network, no production project. They are not photographs of a
// phone, and nothing here proves how a real device draws the screens.
//
// Run light:  flutter test test/brand_preview_test.dart --update-goldens
// Run dark:   flutter test test/brand_preview_test.dart --update-goldens \
//               --dart-define=BORHAN_DARK=true
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:madarek/app.dart';
import 'package:madarek/core/providers/lecture_content_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_content_repository.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_repository.dart';
import 'package:madarek/features/student/data/repositories/mock_student_repository.dart';
import 'package:madarek/features/student/presentation/providers/student_providers.dart';
import 'package:madarek/core/providers/auth_provider.dart';
import 'package:madarek/features/exam/data/exam_exit_repository.dart';
import 'package:madarek/features/exam/data/exam_start_repository.dart';
import 'package:madarek/features/exam/data/secure_screen.dart';
import 'package:madarek/features/grading/data/repositories/mock_grading_repository.dart';
import 'package:madarek/features/grading/presentation/providers/grading_providers.dart';
import 'package:madarek/features/grading/presentation/pages/grade_submission_page.dart';
import 'package:madarek/features/grading/presentation/pages/grading_queue_page.dart';
import 'package:madarek/features/reports/data/repositories/mock_parent_reports_repository.dart';
import 'package:madarek/features/reports/presentation/providers/parent_reports_providers.dart';
import 'package:madarek/features/teacher/presentation/pages/teacher_students_page.dart';
import 'package:madarek/features/legal/presentation/pages/privacy_policy_page.dart';
import 'package:madarek/features/student/presentation/widgets/plan_banner.dart';
import 'package:madarek/features/lecture/presentation/pages/lecture_details_page.dart';
import 'package:madarek/features/lecture/presentation/pages/take_quiz_page.dart';
import 'package:madarek/shared/models/app_user.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/core/theme/theme_mode_provider.dart';

const _dark = bool.fromEnvironment('BORHAN_DARK');
const _suffix = _dark ? 'dark' : 'light';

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

  // The icon glyphs come from the engine's own font files, which a widget test
  // does not bundle. Without them every icon draws as an empty square, which
  // would misrepresent the screens in a preview.
  final icons = File(
    '${Platform.environment['FLUTTER_ROOT'] ?? '/tmp/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons')
      ..addFont(Future.value(icons.readAsBytesSync().buffer.asByteData()));
    await iconLoader.load();
  }
}

/// The app defaults to light and restores the saved choice, so a dark
/// preview has to pin the mode or every *_dark shot of the full app is
/// really a light one.
class _FixedThemeMode extends ThemeModeNotifier {
  @override
  ThemeMode build() => _dark ? ThemeMode.dark : ThemeMode.light;
}

Widget _app() => ProviderScope(
  overrides: [
    themeModeProvider.overrideWith(_FixedThemeMode.new),
    authRepositoryProvider.overrideWithValue(MockAuthRepository()),
    lectureRepositoryProvider.overrideWithValue(MockLectureRepository()),
    lectureContentRepositoryProvider.overrideWithValue(
      MockLectureContentRepository(),
    ),
    studentRepositoryProvider.overrideWithValue(MockStudentRepository()),
  ],
  child: const MadarekApp(),
);

Future<void> _shot(WidgetTester tester, String name) async {
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/${name}_$_suffix.png'),
  );
}

void main() {
  testWidgets('previews of the screens in the current identity', (tester) async {
    await _loadCairo();
    tester.view.physicalSize = const Size(1080, 2160);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_app());
    // Images are decoded off the frame, so a preview that only pumps frames
    // draws the brand mark as an empty tile. Decode it first.
    await tester.runAsync(() async {
      await precacheImage(
        const AssetImage('assets/brand/mark.png'),
        tester.element(find.byType(MaterialApp)),
      );
    });
    await tester.pump(const Duration(milliseconds: 5600));
    await tester.pumpAndSettle();
    await _shot(tester, '01_login');

    await tester.tap(find.text('إنشاء حساب جديد كطالب'));
    await tester.pumpAndSettle();
    await _shot(tester, '02_registration');

    await tester.tap(find.text('لدي حساب بالفعل — تسجيل الدخول'));
    await tester.pumpAndSettle();

    // The student gate takes the code alone, and any code lands on the
    // mock student; staff (and the admin, secretly) use the teacher gate
    // with email and password. Typing a staff id into the student gate
    // previews the student dashboard three times.
    for (final (name, identifier) in [
      ('03_student', 'student-001'),
      ('04_teacher', 'teacher-001'),
      ('05_admin', 'admin-001'),
    ]) {
      if (identifier == 'student-001') {
        await tester.tap(find.text('طالب'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, 'ABC12345');
      } else {
        await tester.tap(find.text('مدرس'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField).first,
          '$identifier@madarek.com',
        );
        await tester.enterText(find.byType(TextField).last, 'test-password');
      }
      await tester.ensureVisible(find.text('دخول'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('دخول'));
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      await _shot(tester, name);
      await tester.tap(find.byTooltip('تسجيل الخروج'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('previews of the lecture, the exam and grading', (tester) async {
    await _loadCairo();
    tester.view.physicalSize = const Size(1080, 2160);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const student = AppUser(id: 'student-001', name: 'أحمد محمد', role: UserRole.student);
    const teacher = AppUser(id: 'teacher-001', name: 'د. محمد أحمد', role: UserRole.teacher);

    for (final (name, home, user) in [
      ('06_lecture', const LectureDetailsPage(lectureId: 'lecture-1'), student),
      ('07_exam', const TakeQuizPage(quizId: 'quiz-1'), student),
      ('08_grading', const GradingQueuePage(), teacher),
      (
        '12_field',
        const Scaffold(body: _FieldPreview()),
        student,
      ),
      (
        '11_grade_submission',
        const GradeSubmissionPage(submissionId: 'grading-sub-1'),
        teacher,
      ),
      // The policy has to show the owner's address in the body, so it is
      // previewed like the rest of the screens.
      ('09_privacy', const PrivacyPolicyPage(), student),
      // The plan-ended panel is a state, not a screen: it is previewed on its
      // own so its contrast is checked in both modes.
      (
        '10_plan_ended',
        Scaffold(body: PlanBanner(endsAt: DateTime(2026, 12, 1))),
        student,
      ),
      // The teacher's way out when a student changes phone: the binding state
      // and the reset button have to be visible in both modes.
      ('13_device_students', const TeacherStudentsPage(), teacher),
    ]) {
      await tester.pumpWidget(_scoped(home: home, user: user));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await _shotPage(tester, name);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  });
}

/// A filled field with its label floated, which is the state the label gap has
/// to survive.
class _FieldPreview extends StatelessWidget {
  const _FieldPreview();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextFormField(
          initialValue: 'CODE1234',
          decoration: const InputDecoration(labelText: 'كود التفعيل'),
        ),
        const SizedBox(height: 16),
        TextFormField(
          initialValue: 'أحمد محمد',
          decoration: const InputDecoration(labelText: 'اسم الطالب'),
        ),
      ],
    ),
  );
}

Widget _scoped({required Widget home, AppUser? user}) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(MockAuthRepository()),
    lectureRepositoryProvider.overrideWithValue(MockLectureRepository()),
    lectureContentRepositoryProvider.overrideWithValue(
      MockLectureContentRepository(),
    ),
    studentRepositoryProvider.overrideWithValue(MockStudentRepository()),
    gradingRepositoryProvider.overrideWithValue(MockGradingRepository()),
    parentReportsRepositoryProvider.overrideWithValue(
      MockParentReportsRepository(),
    ),
    examStartRepositoryProvider.overrideWithValue(
      InMemoryExamStartRepository(startedAt: DateTime.now()),
    ),
    examExitRepositoryProvider.overrideWithValue(InMemoryExamExitRepository()),
    secureScreenProvider.overrideWithValue(const NoopSecureScreen()),
    if (user != null)
      authControllerProvider.overrideWith(
        (ref) => AuthController(MockAuthRepository())..syncUser(user),
      ),
  ],
  child: MaterialApp(
    theme: _dark ? BorhanTheme.dark : BorhanTheme.light,
    debugShowCheckedModeBanner: false,
    builder: (context, child) => MediaQuery(
      // A phone has a status bar; without it the app bar sits under the notch
      // in a preview and looks clipped when it is not.
      data: MediaQuery.of(context).copyWith(
        padding: const EdgeInsets.only(top: 24),
        viewPadding: const EdgeInsets.only(top: 24),
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: home,
  ),
);

Future<void> _shotPage(WidgetTester tester, String name) async {
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/${name}_$_suffix.png'),
  );
}
