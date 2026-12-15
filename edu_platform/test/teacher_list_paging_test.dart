import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/providers/auth_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/admin/data/repositories/mock_admin_repository.dart';
import 'package:madarek/features/admin/domain/models/teacher_profile.dart';
import 'package:madarek/features/admin/domain/repositories/admin_repository.dart';
import 'package:madarek/features/admin/presentation/pages/teacher_management_page.dart';
import 'package:madarek/features/admin/presentation/providers/admin_providers.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/shared/models/app_user.dart';

TeacherProfile _teacher(int index) => TeacherProfile(
  id: 'teacher-${index.toString().padLeft(3, '0')}',
  name: 'مدرس رقم $index',
  email: 'teacher$index@example.com',
  phone: '0100000000$index',
  allowedGrades: const [3],
  isActive: true,
  studentCount: index,
);

void main() {
  testWidgets('a long teacher list opens one page and loads the rest', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(MockAuthRepository()),
          adminRepositoryProvider.overrideWithValue(
            MockAdminRepository(
              teachers: [for (var index = 1; index <= 60; index++) _teacher(index)],
            ),
          ),
          authControllerProvider.overrideWith(
            (ref) => AuthController(MockAuthRepository())
              ..syncUser(
                const AppUser(
                  id: 'admin-001',
                  name: 'أدمن',
                  role: UserRole.admin,
                ),
              ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          home: const TeacherManagementPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('مدرس رقم 1'), findsOneWidget);
    expect(find.text('مدرس رقم 60'), findsNothing);

    final list = find.byType(Scrollable).first;
    final more = find.byKey(const Key('load-more-teachers'));
    await tester.scrollUntilVisible(more, 400, scrollable: list);
    await tester.tap(more);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('مدرس رقم 60'),
      400,
      scrollable: list,
    );
    expect(find.text('مدرس رقم 60'), findsOneWidget);
    expect(find.byKey(const Key('load-more-teachers')), findsNothing);
  });

  test('one page holds the same number the interface promises', () {
    expect(AdminRepository.pageSize, 50);
  });

  testWidgets('editing a teacher shows the login address but does not edit it', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(MockAuthRepository()),
          adminRepositoryProvider.overrideWithValue(MockAdminRepository()),
          authControllerProvider.overrideWith(
            (ref) => AuthController(MockAuthRepository())
              ..syncUser(
                const AppUser(
                  id: 'admin-001',
                  name: 'أدمن',
                  role: UserRole.admin,
                ),
              ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          home: const TeacherManagementPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('تعديل بيانات المدرس').first);
    await tester.pumpAndSettle();

    final email = tester.widget<TextField>(
      find.byKey(const Key('teacher-email')),
    );
    // The address is shown, and the admin is told plainly that it is not the
    // thing this form changes.
    expect(email.enabled, isFalse);
    expect(find.text('إيميل الدخول مش بيتغير من هنا.'), findsOneWidget);
  });
}
