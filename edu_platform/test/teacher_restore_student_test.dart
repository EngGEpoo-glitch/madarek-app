import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/device/device_binding.dart';
import 'package:madarek/core/providers/auth_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/reports/data/repositories/mock_parent_reports_repository.dart';
import 'package:madarek/features/reports/presentation/pages/parent_reports_page.dart';
import 'package:madarek/features/reports/presentation/providers/parent_reports_providers.dart';
import 'package:madarek/features/attendance/data/repositories/mock_attendance_repository.dart';
import 'package:madarek/features/attendance/presentation/attendance_providers.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_repository.dart';
import 'package:madarek/features/teacher/presentation/pages/teacher_students_page.dart';
import 'package:madarek/features/teacher_tracking/data/repositories/mock_teacher_tracking_repository.dart';
import 'package:madarek/features/teacher_tracking/presentation/teacher_tracking_providers.dart';
import 'package:madarek/shared/models/app_user.dart';
import 'package:madarek/shared/models/parent_report.dart';

/// Records the restores the screen asks for, with the teacher it acts for.
class _RecordingBindingService implements DeviceBindingService {
  final List<(String, String)> restored = [];

  @override
  Future<void> archive({
    required String studentId,
    required String teacherUid,
    bool archived = true,
  }) async {}

  @override
  Future<void> restore({
    required String studentId,
    required String teacherUid,
  }) async {
    restored.add((studentId, teacherUid));
  }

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

const _active = ParentReportStudent(
  id: 'student-active',
  name: 'سارة أحمد',
  grade: 3,
  parentPhone: '01001234567',
  deviceId: 'phone-a',
);

const _archived = ParentReportStudent(
  id: 'student-archived',
  name: 'محمد علي',
  grade: 3,
  parentPhone: '01007654321',
  status: 'archived',
);

Widget _page(
  _RecordingBindingService service,
  List<ParentReportStudent> students, {
  ThemeData? theme,
  Widget home = const TeacherStudentsPage(),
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
    parentReportsRepositoryProvider.overrideWithValue(
      MockParentReportsRepository(students: students),
    ),
    deviceBindingServiceProvider.overrideWithValue(service),
    lectureRepositoryProvider.overrideWithValue(MockLectureRepository()),
    teacherTrackingRepositoryProvider.overrideWithValue(
      const MockTeacherTrackingRepository(),
    ),
    attendanceRepositoryProvider.overrideWithValue(MockAttendanceRepository()),
  ],
  child: MaterialApp(
    theme: theme ?? AppTheme.light,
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

  final roots = [
    Platform.environment['FLUTTER_ROOT'],
    '${Platform.environment['HOME']}/workspace/tools/flutter',
    '/tmp/flutter',
  ];
  for (final root in roots) {
    if (root == null) continue;
    final icons = File(
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (icons.existsSync()) {
      final iconLoader = FontLoader('MaterialIcons')
        ..addFont(Future.value(icons.readAsBytesSync().buffer.asByteData()));
      await iconLoader.load();
      break;
    }
  }
}

void main() {
  group('the archived split', () {
    test('one page splits active from archived, cursor untouched', () async {
      final repository = MockParentReportsRepository(
        students: const [_active, _archived],
      );
      final page = await repository.getTeacherStudents();
      expect(page.students.map((s) => s.id), ['student-active']);
      expect(page.archivedStudents.map((s) => s.id), ['student-archived']);
      expect(page.archivedStudents.single.isArchived, isTrue);
      expect(page.hasMore, isFalse);
    });
  });

  group('the teacher students screen', () {
    testWidgets('archived students get their own section and restore asks '
        'first, like the admin restoring a teacher', (tester) async {
      final service = _RecordingBindingService();
      await tester.pumpWidget(_page(service, const [_active, _archived]));
      await tester.pumpAndSettle();

      // Tracking is on the page; the archived student is not in it.
      expect(find.text('تقارير المحاضرات'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('طلاب مؤرشفون'),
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
      expect(find.text('طلاب مؤرشفون'), findsOneWidget);
      expect(find.text('محمد علي'), findsOneWidget);
      expect(
        find.byKey(const Key('restore-student-student-archived')),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const Key('restore-student-student-archived')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('restore-student-student-archived')),
      );
      await tester.pumpAndSettle();

      // The confirmation promises the record comes back untouched, and
      // cancelling restores nothing.
      expect(find.text('استرجاع «محمد علي»؟'), findsOneWidget);
      expect(find.textContaining('مفيش حاجة هتتغير'), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(service.restored, isEmpty);

      await tester.tap(
        find.byKey(const Key('restore-student-student-archived')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-restore-student')));
      await tester.pumpAndSettle();

      expect(service.restored, [('student-archived', 'teacher-001')]);
    });

    testWidgets('a teacher with only archived students still sees them, '
        'with no tracking section', (tester) async {
      final service = _RecordingBindingService();
      await tester.pumpWidget(_page(service, const [_archived]));
      await tester.pumpAndSettle();

      expect(find.text('مفيش طلاب على حسابك لسه.'), findsNothing);
      expect(find.text('تقارير المحاضرات'), findsNothing);
      expect(find.text('طلاب مؤرشفون'), findsOneWidget);
      expect(find.text('استرجاع الطالب'), findsOneWidget);
    });

    testWidgets('parent reports never list an archived student', (
      tester,
    ) async {
      final service = _RecordingBindingService();
      await tester.pumpWidget(
        _page(service, const [
          _active,
          _archived,
        ], home: const ParentReportsPage()),
      );
      await tester.pumpAndSettle();

      expect(find.text('سارة أحمد'), findsOneWidget);
      expect(find.text('محمد علي'), findsNothing);
    });

    for (final (name, theme) in [
      ('archived_students_light', AppTheme.light),
      ('archived_students_dark', AppTheme.dark),
    ]) {
      testWidgets('golden: $name', (tester) async {
        await _loadCairo();
        tester.view.physicalSize = const Size(1080, 2160);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final service = _RecordingBindingService();
        await tester.pumpWidget(
          _page(service, const [_archived], theme: theme),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/$name.png'),
        );
      });
    }
  });
}
