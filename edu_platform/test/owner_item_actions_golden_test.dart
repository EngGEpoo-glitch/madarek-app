import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/features/lecture/presentation/widgets/owner_item_actions.dart';

Widget _host(ThemeData theme, void Function(BuildContext) open) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: theme,
  builder: (context, child) => Directionality(
    textDirection: TextDirection.rtl,
    child: child ?? const SizedBox.shrink(),
  ),
  home: Scaffold(
    body: Builder(
      builder: (context) => Center(
        child: FilledButton(
          onPressed: () => open(context),
          child: const Text('افتح'),
        ),
      ),
    ),
  ),
);

/// Goldens must draw with the app's Cairo font and real icons, not the test
/// font, or Arabic text measures wider than it does on a phone.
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
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadCairo();
    // The menu's haptic tick has no platform side in a test.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async => null,
        );
  });
  for (final (name, theme) in [
    ('light', BorhanTheme.light),
    ('dark', BorhanTheme.dark),
  ]) {
    testWidgets('owner long-press menu in $name mode', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _host(theme, (context) => showOwnerItemMenu(context, title: 'محاضرتي')),
      );
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();

      expect(find.text('فتح'), findsOneWidget);
      expect(find.text('تعديل'), findsOneWidget);
      expect(find.text('حذف'), findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/owner_menu_$name.png'),
      );
    });

    testWidgets('delete confirmation by name in $name mode', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _host(
          theme,
          (context) => confirmOwnerDelete(
            context,
            title: 'محاضرتي',
            consequences: lectureDeleteConsequences,
          ),
        ),
      );
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();

      expect(find.text('حذف «محاضرتي»؟'), findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/owner_delete_confirm_$name.png'),
      );
    });
  }
}
