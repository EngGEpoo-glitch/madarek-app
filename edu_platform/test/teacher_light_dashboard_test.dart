// The teacher light board: greeting with the real name, the 2x2 numbers
// from data the app already loads, quick actions, student search/filters,
// the archive bottom sheet, and light/dark goldens.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:madarek/core/device/device_binding.dart';
import 'package:madarek/core/providers/auth_provider.dart';
import 'package:madarek/core/providers/lecture_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/grading/data/repositories/mock_grading_repository.dart';
import 'package:madarek/features/grading/presentation/providers/grading_providers.dart';
import 'package:madarek/features/reports/data/repositories/mock_parent_reports_repository.dart';
import 'package:madarek/features/reports/presentation/providers/parent_reports_providers.dart';
import 'package:madarek/features/teacher/presentation/pages/teacher_dashboard.dart';
import 'package:madarek/features/teacher/presentation/pages/teacher_students_page.dart';
import 'package:madarek/shared/models/app_user.dart';
import 'package:madarek/shared/models/lecture.dart';
import 'package:madarek/shared/models/parent_report.dart';

class _RecordingBindingService implements DeviceBindingService {
  final List<String> archived = [];

  @override
  Future<void> archive({
    required String studentId,
    required String teacherUid,
    bool archived = true,
  }) async => this.archived.add(studentId);

  @override
  Future<void> restore({
    required String studentId,
    required String teacherUid,
  }) async {}

  @override
  Future<DeviceBindingOutcome> enforce({
    required String studentId,
    required String deviceId,
  }) async => DeviceBindingOutcome.allowed;

  @override
  Future<void> reset({
    required String studentId,
    required String teacherUid,
  }) async {}
}

const _students = [
  ParentReportStudent(
    id: 'student-001',
    name: 'سارة أحمد',
    grade: 3,
    parentPhone: '01001234567',
    deviceId: 'phone-a',
  ),
  ParentReportStudent(
    id: 'student-002',
    name: 'يوسف حسن',
    grade: 3,
    parentPhone: '',
  ),
  ParentReportStudent(
    id: 'student-003',
    name: 'محمد علي',
    grade: 2,
    parentPhone: '01007654321',
    status: 'archived',
  ),
];

Widget _scoped({
  required Widget home,
  _RecordingBindingService? service,
  ThemeData? theme,
}) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(MockAuthRepository()),
    authControllerProvider.overrideWith(
      (ref) => AuthController(MockAuthRepository())
        ..syncUser(
          const AppUser(
            id: 'teacher-001',
            name: 'د. محمد أحمد',
            role: UserRole.teacher,
          ),
        ),
    ),
    lecturesProvider.overrideWith(
      (ref) => const [
        Lecture(
          id: 'lecture-1',
          title: 'الدرس الأول',
          teacherId: 'teacher-001',
          grade: 3,
        ),
        Lecture(
          id: 'lecture-2',
          title: 'الدرس الثاني',
          teacherId: 'teacher-001',
          grade: 3,
        ),
      ],
    ),
    gradingRepositoryProvider.overrideWithValue(MockGradingRepository()),
    parentReportsRepositoryProvider.overrideWithValue(
      MockParentReportsRepository(students: _students),
    ),
    if (service != null)
      deviceBindingServiceProvider.overrideWithValue(service),
  ],
  child: MaterialApp(
    theme: theme ?? BorhanTheme.light,
    debugShowCheckedModeBanner: false,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: home,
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
  testWidgets('greeting, real numbers, quick actions, students preview', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scoped(home: const TeacherDashboard()));
    await tester.pumpAndSettle();

    expect(find.text('أهلًا بيك 👋'), findsOneWidget);
    expect(find.text('د. محمد أحمد'), findsWidgets);
    // 2 active students, 2 lectures, 1 bound code, 1 waiting homework —
    // all from the mock data above, nothing invented.
    expect(find.text('طالب نشط'), findsOneWidget);
    expect(find.text('كود مربوط بموبايل'), findsOneWidget);
    expect(find.text('واجب مستني تصحيح'), findsOneWidget);
    expect(find.text('2'), findsWidgets);
    expect(find.text('1'), findsWidgets);

    expect(find.text('إجراءات سريعة'), findsOneWidget);
    for (final label in ['محاضرة', 'اختبار', 'طالب', 'تصحيح']) {
      expect(find.text(label), findsOneWidget);
    }

    expect(find.text('طلابك'), findsOneWidget);
    expect(find.text('الكل ←'), findsOneWidget);
    expect(find.text('سارة أحمد'), findsOneWidget);
    expect(find.text('يوسف حسن'), findsOneWidget);
    // No weak-connection strip while the data loaded fine.
    expect(find.byKey(const Key('teacher-offline-banner')), findsNothing);
  });

  testWidgets('weak-connection strip shows when forced on', (tester) async {
    await tester.pumpWidget(
      _scoped(home: const TeacherDashboard(showOfflineBanner: true)),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('النت ضعيف — التعديلات هتتحفظ وتتبعت أول ما النت يرجع'),
      findsOneWidget,
    );
  });

  testWidgets('search and filters narrow the preview, empty state shows', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scoped(home: const TeacherDashboard()));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('teacher-student-search')),
      'سارة',
    );
    await tester.pumpAndSettle();
    expect(find.text('سارة أحمد'), findsOneWidget);
    expect(find.text('يوسف حسن'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('teacher-student-search')),
      'طالب مش موجود',
    );
    await tester.pumpAndSettle();
    expect(find.text('🔍 مفيش طالب مطابق للبحث ده'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('teacher-student-search')), '');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('teacher-student-filter-archived')));
    await tester.pumpAndSettle();
    expect(find.text('محمد علي'), findsOneWidget);
    expect(find.text('سارة أحمد'), findsNothing);

    await tester.tap(find.byKey(const Key('teacher-student-filter-active')));
    await tester.pumpAndSettle();
    expect(find.text('سارة أحمد'), findsOneWidget);
    expect(find.text('محمد علي'), findsNothing);
  });

  testWidgets('trash opens the archive sheet; cancel archives nothing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = _RecordingBindingService();
    await tester.pumpWidget(
      _scoped(home: const TeacherDashboard(), service: service),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const Key('archive-student-student-001')),
    );
    await tester.tap(find.byKey(const Key('archive-student-student-001')));
    await tester.pumpAndSettle();
    // Archiving, said plainly — not a permanent delete.
    expect(find.text('أرشفة الطالب'), findsOneWidget);
    expect(find.textContaining('مفيش حاجة بتتمسح'), findsOneWidget);
    expect(find.text('إلغاء'), findsOneWidget);

    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(service.archived, isEmpty);

    await tester.tap(find.byKey(const Key('archive-student-student-001')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-archive-student')));
    await tester.pumpAndSettle();
    expect(service.archived, ['student-001']);
  });

  testWidgets('students page filter shows archived with restore only', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scoped(home: const TeacherStudentsPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('teacher-student-filter-archived')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('restore-student-student-003')),
    );
    await tester.pumpAndSettle();
    expect(find.text('طلاب مؤرشفون'), findsOneWidget);
    expect(find.byKey(const Key('student-profile-student-001')), findsNothing);
  });

  for (final (name, theme) in [
    ('teacher_light_dashboard_light', BorhanTheme.light),
    ('teacher_light_dashboard_dark', BorhanTheme.dark),
  ]) {
    testWidgets('golden: $name', (tester) async {
      await _loadCairo();
      tester.view.physicalSize = const Size(1080, 3000);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _scoped(
          home: const TeacherDashboard(showOfflineBanner: true),
          theme: theme,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/$name.png'),
      );
    });
  }
}
