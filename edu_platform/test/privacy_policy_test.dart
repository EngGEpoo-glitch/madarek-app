import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/legal/presentation/pages/privacy_policy_page.dart';

Widget _page() => MaterialApp(
  theme: AppTheme.light,
  builder: (context, child) => Directionality(
    textDirection: TextDirection.rtl,
    child: child ?? const SizedBox.shrink(),
  ),
  home: const PrivacyPolicyPage(),
);

void main() {
  testWidgets('the policy is readable inside the app', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_page());
    await tester.pumpAndSettle();

    expect(find.text('سياسة الخصوصية'), findsOneWidget);
    expect(find.text('آخر تحديث: 16 ديسمبر 2026'), findsOneWidget);
    expect(find.text('عن التطبيق'), findsOneWidget);
    expect(find.textContaining('لا نجمع الموقع الجغرافي'), findsOneWidget);

    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('من يرى بياناتك'), 300, scrollable: list);
    expect(find.text('من يرى بياناتك'), findsOneWidget);
    expect(find.textContaining('لا نبيع بياناتك'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('حقوقك'), 300, scrollable: list);
    expect(find.text('حقوقك'), findsOneWidget);
  });

  testWidgets('the contact line is the owner real address, not a placeholder', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_page());
    await tester.pumpAndSettle();

    expect(privacyContactEmail, '852yousef123987@gmail.com');
    await tester.scrollUntilVisible(
      find.text(privacyContactEmail),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(privacyContactEmail), findsOneWidget);
    // No bracketed placeholder is left anywhere on the page.
    expect(find.textContaining('[البريد'), findsNothing);
  });
}
