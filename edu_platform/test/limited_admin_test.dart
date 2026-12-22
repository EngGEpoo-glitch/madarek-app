// Limited admins: a full batch of codes but never a single one, renewal
// by code with no student data shown, the owner's create/suspend desk,
// sign-in from the student code field, and a route guard that keeps the
// limited role out of the owner's area. The Firestore rules half of every
// one of these boundaries is pinned in test_rules/firestore.rules.test.mjs.
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/router/route_guard.dart';
import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/features/admin/data/repositories/firestore_limited_admins_repository.dart';
import 'package:madarek/features/admin/data/repositories/mock_admin_repository.dart';
import 'package:madarek/features/admin/data/repositories/mock_limited_admins_repository.dart';
import 'package:madarek/features/admin/domain/code_batches.dart';
import 'package:madarek/features/admin/domain/models/limited_admin.dart';
import 'package:madarek/features/admin/presentation/pages/limited_admin_dashboard.dart';
import 'package:madarek/features/admin/presentation/pages/limited_admins_page.dart';
import 'package:madarek/features/admin/presentation/pages/renew_by_code_page.dart';
import 'package:madarek/features/admin/presentation/providers/admin_providers.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/auth/presentation/pages/login_page.dart';
import 'package:madarek/shared/models/app_user.dart';
import 'package:material_ui/material_ui.dart';

const limited = AppUser(
  id: 'limited-001',
  name: 'أدمن محدود',
  role: UserRole.limitedAdmin,
);
const owner = AppUser(id: 'admin-001', name: 'الأونر', role: UserRole.admin);

Widget _scoped(
  Widget home, {
  MockLimitedAdminsRepository? limitedRepo,
  bool dark = false,
}) => ProviderScope(
  overrides: [
    adminRepositoryProvider.overrideWithValue(MockAdminRepository()),
    limitedAdminsRepositoryProvider.overrideWithValue(
      limitedRepo ?? MockLimitedAdminsRepository(),
    ),
    authRepositoryProvider.overrideWithValue(MockAuthRepository()),
  ],
  child: MaterialApp(
    theme: dark ? BorhanTheme.dark : BorhanTheme.light,
    home: home,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
  ),
);

void main() {
  group('batch-only code generation', () {
    test('limited chunks are never a single code', () {
      expect(limitedCodeBatchSizes(2), [2]);
      expect(limitedCodeBatchSizes(200), [200]);
      expect(limitedCodeBatchSizes(201), [199, 2]);
      expect(limitedCodeBatchSizes(401), [200, 199, 2]);
      expect(limitedCodeBatchSizes(10000).fold<int>(0, (a, b) => a + b), 10000);
      expect(limitedCodeBatchSizes(10000).every((size) => size >= 2), isTrue);
      expect(() => limitedCodeBatchSizes(1), throwsArgumentError);
      expect(() => limitedCodeBatchSizes(0), throwsArgumentError);
    });

    test('the owner chunking is unchanged, single code included', () {
      expect(codeBatchSizes(1), [1]);
      expect(codeBatchSizes(201), [200, 1]);
    });
  });

  group('login code shape', () {
    test('eight characters from the student-code alphabet', () {
      expect(isValidLimitedAdminCode('ADMN2345'), isTrue);
      expect(isValidLimitedAdminCode('ADMIN23'), isFalse);
      expect(isValidLimitedAdminCode('ADMN23455'), isFalse);
      expect(isValidLimitedAdminCode('ADMIN10O'), isFalse);
      expect(isValidLimitedAdminCode('admn2345'), isFalse);
      final generated = generateLimitedAdminCode(Random(7));
      expect(isValidLimitedAdminCode(generated), isTrue);
    });
  });

  group('route guard', () {
    test('a limited admin lands on their own dashboard', () {
      expect(routeRedirect(user: limited, location: '/'), '/limited-admin');
      expect(
        routeRedirect(user: limited, location: '/login'),
        '/limited-admin',
      );
      expect(routeRedirect(user: limited, location: '/limited-admin'), isNull);
    });

    test('a limited admin cannot open the owner area', () {
      expect(
        routeRedirect(user: limited, location: '/admin'),
        '/limited-admin',
      );
      expect(
        routeRedirect(user: limited, location: '/admin/teachers'),
        '/limited-admin',
      );
      expect(
        routeRedirect(user: limited, location: '/admin/support'),
        '/limited-admin',
      );
      expect(
        routeRedirect(user: limited, location: '/teacher/students'),
        '/limited-admin',
      );
    });

    test('the owner keeps the owner area and not the limited one', () {
      expect(routeRedirect(user: owner, location: '/admin'), isNull);
      expect(routeRedirect(user: owner, location: '/admin/admins'), isNull);
      expect(routeRedirect(user: owner, location: '/limited-admin'), '/admin');
    });
  });

  group('limited dashboard', () {
    for (final dark in [false, true]) {
      testWidgets(
        'shows only the limited tools in ${dark ? 'dark' : 'light'}',
        (tester) async {
          await tester.pumpWidget(
            _scoped(const LimitedAdminDashboard(), dark: dark),
          );
          await tester.pumpAndSettle();

          expect(find.text('إدارة محدودة'), findsOneWidget);
          expect(find.text('المدرسون'), findsWidgets);
          expect(find.text('الباقات'), findsOneWidget);
          expect(find.text('باقة أكواد'), findsOneWidget);
          expect(find.text('تجديد بالكود'), findsOneWidget);
          // No student surface at all: no counts, no support queue.
          expect(find.textContaining('طالب •'), findsNothing);
          expect(find.text('بلاغات الدعم الفني'), findsNothing);
          expect(find.text('إجمالي الطلاب'), findsNothing);
          expect(find.text('الطلاب'), findsNothing);
          // Permissions are fixed: no toggles anywhere on this surface.
          expect(find.byType(Switch), findsNothing);
          expect(find.byType(Checkbox), findsNothing);
          // Teachers can be added and archived, not edited.
          expect(find.text('إضافة مدرس'), findsOneWidget);
          expect(find.byTooltip('تعديل بيانات المدرس'), findsNothing);
          expect(find.byTooltip('أرشفة المدرس'), findsWidgets);
        },
      );
    }
  });

  group('owner desk: create, suspend, restore', () {
    testWidgets('creating an admin by name and code lists them active', (
      tester,
    ) async {
      final repo = MockLimitedAdminsRepository();
      await tester.pumpWidget(
        _scoped(const LimitedAdminsPage(), limitedRepo: repo),
      );
      await tester.pumpAndSettle();
      expect(find.text('لا يوجد أدمن محدودون بعد'), findsOneWidget);
      // Fixed permissions: the owner's desk offers no permission toggles.
      expect(find.byType(Switch), findsNothing);
      expect(find.byType(Checkbox), findsNothing);

      await tester.tap(find.text('إضافة أدمن محدود'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('limited-admin-name')),
        'أحمد المساعد',
      );
      await tester.enterText(
        find.byKey(const Key('limited-admin-code')),
        'AHMED234',
      );
      await tester.tap(find.byKey(const Key('save-limited-admin')));
      await tester.pumpAndSettle();

      expect(find.text('أحمد المساعد'), findsOneWidget);
      expect(find.text('نشط'), findsOneWidget);
      // The code is a password: the list never shows it back.
      expect(find.textContaining('AHMED234'), findsNothing);
    });

    testWidgets('suspending asks first, then the admin reads suspended', (
      tester,
    ) async {
      final repo = MockLimitedAdminsRepository(const [
        LimitedAdminProfile(id: 'limited-9', name: 'سارة', isActive: true),
      ]);
      await tester.pumpWidget(
        _scoped(const LimitedAdminsPage(), limitedRepo: repo),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('suspend-admin-limited-9')));
      await tester.pumpAndSettle();
      expect(find.textContaining('إيقاف «سارة»؟'), findsOneWidget);
      expect((await repo.getLimitedAdmins()).single.isActive, isTrue);

      await tester.tap(find.byKey(const Key('confirm-suspend-admin')));
      await tester.pumpAndSettle();
      expect(find.text('موقوف'), findsOneWidget);
      expect((await repo.getLimitedAdmins()).single.isActive, isFalse);
      expect(find.byKey(const Key('restore-admin-limited-9')), findsOneWidget);
    });
  });

  group('renewal by code', () {
    testWidgets('a student code renews with no student data shown', (
      tester,
    ) async {
      await tester.pumpWidget(_scoped(const Scaffold(body: RenewByCodePage())));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('renew-code-field')),
        'STUDENT2',
      );
      await tester.tap(find.text('جدّد شهر'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('renew-result')), findsOneWidget);
      expect(find.text('اتجدد اشتراك صاحب الكود شهر كامل.'), findsOneWidget);
    });

    testWidgets('an unused teacher code renews its own validity', (
      tester,
    ) async {
      await tester.pumpWidget(_scoped(const Scaffold(body: RenewByCodePage())));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('renew-code-field')),
        'TEACHER2',
      );
      await tester.tap(find.text('جدّد شهر'));
      await tester.pumpAndSettle();

      expect(find.text('اتجددت صلاحية الكود شهر كامل.'), findsOneWidget);
    });

    testWidgets('an unknown code is refused plainly', (tester) async {
      await tester.pumpWidget(_scoped(const Scaffold(body: RenewByCodePage())));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('renew-code-field')),
        'ZZZZ2345',
      );
      await tester.tap(find.text('جدّد شهر'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('renew-result')), findsNothing);
      expect(find.textContaining('مش موجود'), findsOneWidget);
    });
  });

  group('sign-in from the student code field', () {
    testWidgets('the limited admin code opens the limited dashboard', (
      tester,
    ) async {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(path: '/', builder: (context, state) => const LoginPage()),
          GoRoute(
            path: '/limited-admin',
            builder: (context, state) =>
                const Scaffold(body: Text('لوحة الأدمن المحدود')),
          ),
          GoRoute(
            path: '/student',
            builder: (context, state) =>
                const Scaffold(body: Text('لوحة الطالب')),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(MockAuthRepository()),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
            builder: (context, child) => Directionality(
              textDirection: TextDirection.rtl,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'ADMN2345');
      await tester.tap(find.text('دخول'));
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();

      expect(find.text('لوحة الأدمن المحدود'), findsOneWidget);
    });
  });
}
