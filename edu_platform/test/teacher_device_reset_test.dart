import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/device/device_binding.dart';
import 'package:madarek/core/providers/auth_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/reports/data/repositories/mock_parent_reports_repository.dart';
import 'package:madarek/features/reports/presentation/providers/parent_reports_providers.dart';
import 'package:madarek/features/teacher/presentation/pages/teacher_students_page.dart';
import 'package:madarek/shared/models/app_user.dart';
import 'package:madarek/shared/models/parent_report.dart';

/// Records the resets the screen asks for, so the test checks the screen's
/// decision and the teacher it acts for, not Firestore.
class _RecordingBindingService implements DeviceBindingService {
  final List<(String, String)> resets = [];
  final List<String> archived = [];
  final List<String> restored = [];

  @override
  Future<void> archive({
    required String studentId,
    required String teacherUid,
    bool archived = true,
  }) async {
    this.archived.add(studentId);
  }

  @override
  Future<void> restore({
    required String studentId,
    required String teacherUid,
  }) async {
    restored.add(studentId);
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
  }) async {
    resets.add((studentId, teacherUid));
  }
}

Widget _page(_RecordingBindingService service, List<ParentReportStudent> students) =>
    ProviderScope(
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
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const TeacherStudentsPage(),
      ),
    );

void main() {
  group('the device binding rule', () {
    test('an unbound code binds the first phone', () {
      expect(
        decideDeviceBinding(boundDeviceId: null, currentDeviceId: 'phone-a'),
        DeviceBindingOutcome.bind,
      );
      expect(
        decideDeviceBinding(boundDeviceId: '', currentDeviceId: 'phone-a'),
        DeviceBindingOutcome.bind,
      );
    });

    test('the bound phone is allowed', () {
      expect(
        decideDeviceBinding(boundDeviceId: 'phone-a', currentDeviceId: 'phone-a'),
        DeviceBindingOutcome.allowed,
      );
    });

    test('any other phone is refused', () {
      expect(
        decideDeviceBinding(boundDeviceId: 'phone-a', currentDeviceId: 'phone-b'),
        DeviceBindingOutcome.refused,
      );
    });
  });

  group('the teacher device screen', () {
    testWidgets('a bound student can be reset, and the reset is for the teacher',
        (tester) async {
      final service = _RecordingBindingService();
      await tester.pumpWidget(
        _page(service, const [
          ParentReportStudent(
            id: 'student-bound',
            name: 'سارة أحمد',
            grade: 3,
            parentPhone: '01001234567',
            deviceId: 'phone-a',
          ),
        ]),
      );
      await tester.pumpAndSettle();

      expect(find.text('سارة أحمد'), findsOneWidget);
      expect(find.text('الكود متسجل على موبايل الطالب.'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('reset-device-student-bound')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reset-device-student-bound')));
      await tester.pumpAndSettle();

      expect(service.resets, [('student-bound', 'teacher-001')]);
    });

    testWidgets('a teacher archives a student instead of deleting them', (
      tester,
    ) async {
      final service = _RecordingBindingService();
      await tester.pumpWidget(
        _page(service, const [
          ParentReportStudent(
            id: 'student-bound',
            name: 'سارة أحمد',
            grade: 3,
            parentPhone: '01001234567',
            deviceId: 'phone-a',
          ),
        ]),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('archive-student-student-bound')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('archive-student-student-bound')));
      await tester.pumpAndSettle();
      // The confirmation says nothing is deleted, and archiving is confirmed.
      expect(find.textContaining('مفيش حاجة بتتمسح'), findsOneWidget);
      await tester.tap(find.text('أيوه أرشف'));
      await tester.pumpAndSettle();

      expect(service.archived, ['student-bound']);
    });

    testWidgets('an unbound student has nothing to reset', (tester) async {
      final service = _RecordingBindingService();
      await tester.pumpWidget(
        _page(service, const [
          ParentReportStudent(
            id: 'student-free',
            name: 'محمد علي',
            grade: 3,
            parentPhone: '01001234567',
          ),
        ]),
      );
      await tester.pumpAndSettle();

      expect(find.text('الكود لسه متسجلش على أي موبايل.'), findsOneWidget);
      expect(find.byKey(const Key('reset-device-student-free')), findsNothing);
      expect(service.resets, isEmpty);
    });
  });
}
