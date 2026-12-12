import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:madarek/core/config/app_links.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/account/data/account_deletion_repository.dart';
import 'package:madarek/features/account/presentation/pages/delete_account_page.dart';
import 'package:madarek/features/account/presentation/providers/account_providers.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';

Widget _app(InMemoryAccountDeletionRepository deletion) {
  final router = GoRouter(
    initialLocation: '/account/delete',
    routes: [
      GoRoute(
        path: '/account/delete',
        builder: (context, state) => const DeleteAccountPage(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const Scaffold(body: Text('شاشة الدخول')),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(MockAuthRepository()),
      accountDeletionRepositoryProvider.overrideWithValue(deletion),
    ],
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

void main() {
  testWidgets('the button stays shut until the word is typed', (tester) async {
    final deletion = InMemoryAccountDeletionRepository();
    // The screen is a list; on a short test viewport the button below the
    // password field is never built, so give it the room a phone has.
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(deletion));
    await tester.pumpAndSettle();

    FilledButton button() => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'حذف حسابي نهائيًا'),
    );

    expect(button().onPressed, isNull);

    await tester.enterText(find.byType(TextField).first, 'احذف');
    await tester.pump();
    expect(button().onPressed, isNull);

    // The word alone is not enough any more: the password proves the account.
    await tester.enterText(find.byType(TextField).first, 'حذف');
    await tester.pump();
    expect(button().onPressed, isNull);

    await tester.enterText(find.byType(TextField).last, 'CODE1234');
    await tester.pump();
    expect(button().onPressed, isNotNull);
  });

  testWidgets('deleting asks once more, then leaves for the login screen', (
    tester,
  ) async {
    final deletion = InMemoryAccountDeletionRepository();
    // The screen is a list; on a short test viewport the button below the
    // password field is never built, so give it the room a phone has.
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(deletion));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'حذف');
    await tester.enterText(find.byType(TextField).last, 'CODE1234');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'حذف حسابي نهائيًا'));
    await tester.pumpAndSettle();

    // The dialog is on screen and nothing has been deleted yet.
    expect(find.text('هل أنت متأكد؟'), findsOneWidget);
    expect(deletion.calls, 0);

    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(deletion.calls, 0);

    await tester.tap(find.widgetWithText(FilledButton, 'حذف حسابي نهائيًا'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نعم، احذف حسابي'));
    await tester.pumpAndSettle();

    expect(deletion.calls, 1);
    expect(find.text('شاشة الدخول'), findsOneWidget);
  });

  testWidgets('a failed delete is said out loud and the account stays', (
    tester,
  ) async {
    final deletion = InMemoryAccountDeletionRepository()
      ..failWith = StateError('backend down');
    // The screen is a list; on a short test viewport the button below the
    // password field is never built, so give it the room a phone has.
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(deletion));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'حذف');
    await tester.enterText(find.byType(TextField).last, 'CODE1234');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'حذف حسابي نهائيًا'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نعم، احذف حسابي'));
    await tester.pumpAndSettle();

    expect(find.text('تعذر حذف الحساب. حاول مرة أخرى.'), findsOneWidget);
    // Still on the deletion page, not bounced to the login screen.
    expect(find.text('حذف الحساب'), findsWidgets);
  });

  testWidgets('the web deletion page link goes to the one constant', (
    tester,
  ) async {
    final deletion = InMemoryAccountDeletionRepository();
    final opened = <Uri>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(MockAuthRepository()),
          accountDeletionRepositoryProvider.overrideWithValue(deletion),
          urlLauncherProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return true;
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          home: const DeleteAccountPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('صفحة حذف الحساب على الويب'));
    await tester.pumpAndSettle();

    expect(opened, [Uri.parse(AppLinks.deleteAccountWebUrl)]);
  });
}
