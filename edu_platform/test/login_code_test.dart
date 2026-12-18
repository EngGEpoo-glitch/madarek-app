import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/auth/presentation/pages/login_page.dart';

/// A student keeps a code and nothing else, so the code alone has to open the
/// app on their own phone.
void main() {
  Widget page() {
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (context, state) => const LoginPage()),
        GoRoute(
          path: '/student',
          builder: (context, state) =>
              const Scaffold(body: Text('لوحة الطالب')),
        ),
        GoRoute(
          path: '/admin',
          builder: (context, state) =>
              const Scaffold(body: Text('لوحة الإدارة')),
        ),
        GoRoute(
          path: '/teacher',
          builder: (context, state) =>
              const Scaffold(body: Text('لوحة المدرس')),
        ),
      ],
    );
    return ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(MockAuthRepository())],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }

  testWidgets('a code alone signs a student in, with no password', (tester) async {
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'ABC12345');
    await tester.tap(find.text('دخول'));
    // Laser scan + welcome card run on timers before navigation.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    expect(find.text('لوحة الطالب'), findsOneWidget);
  });

  testWidgets('an empty form is refused before anything is sent', (tester) async {
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();

    await tester.tap(find.text('دخول'));
    await tester.pumpAndSettle();

    expect(find.text('كود الطالب ٨ حروف، راجعه وكتبه كامل.'), findsOneWidget);
  });

  testWidgets('staff still sign in with an identifier and a password', (
    tester,
  ) async {
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();

    // The admin has no visible gate: staff enter through the teacher gate.
    await tester.tap(find.text('مدرس'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      'admin-001@madarek.com',
    );
    await tester.enterText(find.byType(TextField).last, 'test-password');
    await tester.tap(find.text('دخول'));
    await tester.pumpAndSettle();

    expect(find.text('لوحة الإدارة'), findsOneWidget);
  });
}
