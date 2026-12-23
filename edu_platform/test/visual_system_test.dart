// نظام الشكل والحالات والتنقل المعتمد (brhn-thsynt-lshkl):
// توكنز، سلّم خط، مقاسات لمس، حالات، تأكيد حذف، شريط ضعف نت، شارة، خانة.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/core/widgets/app_button.dart';
import 'package:madarek/core/widgets/app_text_field.dart';
import 'package:madarek/core/widgets/borhan_entry.dart';
import 'package:madarek/core/widgets/delete_confirm_sheet.dart';
import 'package:madarek/core/widgets/error_view.dart';
import 'package:madarek/core/widgets/loading_view.dart';
import 'package:madarek/core/widgets/state_views.dart';
import 'package:madarek/core/widgets/status_badge.dart';
import 'package:madarek/core/widgets/weak_connection_banner.dart';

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

Widget _app(Widget child, {Brightness brightness = Brightness.light}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: brightness == Brightness.dark ? BorhanTheme.dark : BorhanTheme.light,
    home: Directionality(
      textDirection: TextDirection.rtl,
      // تقليل الحركة في الاختبارات: اللمعة والنبضة واقفين، والشكل ثابت.
      child: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  test('approved light and dark tokens', () {
    final light = BorhanColors.light;
    expect(light.page, const Color(0xFFF8F7F2));
    expect(light.card, const Color(0xFFFFFFFF));
    expect(light.inset, const Color(0xFFF1EFE8));
    expect(light.ink, const Color(0xFF16151B));
    expect(light.muted, const Color(0xFF6D6B77));
    expect(light.blue, const Color(0xFF123A75));
    expect(light.gold, const Color(0xFFDFAC5C));
    expect(light.goldDeep, const Color(0xFFB07E28));
    expect(light.success, const Color(0xFF0E7C4A));
    expect(light.warning, const Color(0xFFB45309));
    expect(light.danger, const Color(0xFFB42318));
    expect(light.locked, const Color(0xFF74727F));

    final dark = BorhanColors.dark;
    expect(dark.page, const Color(0xFF15151B));
    expect(dark.card, const Color(0xFF1D1D26));
    expect(dark.inset, const Color(0xFF101015));
    expect(dark.ink, const Color(0xFFF5F3F0));
    expect(dark.muted, const Color(0xFF9E9CA9));
    expect(dark.blue, const Color(0xFF8FB0F5));
    expect(dark.gold, const Color(0xFFE5B166));
    expect(dark.success, const Color(0xFF5FD3A0));
    expect(dark.warning, const Color(0xFFF5B04C));
    expect(dark.danger, const Color(0xFFF08A80));
    expect(dark.locked, const Color(0xFF9E9CA9));
  });

  test('type scale is only 22/16/14/12 and radii/touch match the preview', () {
    final sizes = <double?>{
      BorhanType.hero.fontSize,
      BorhanType.figure.fontSize,
      BorhanType.screenTitle.fontSize,
      BorhanType.section.fontSize,
      BorhanType.cardTitle.fontSize,
      BorhanType.body.fontSize,
      BorhanType.bodySmall.fontSize,
      BorhanType.secondary.fontSize,
      BorhanType.caption.fontSize,
      BorhanType.chip.fontSize,
      BorhanType.button.fontSize,
      BorhanType.tab.fontSize,
    };
    expect(sizes, {22.0, 16.0, 14.0, 12.0});
    expect(BorhanRadius.card, 20);
    expect(BorhanRadius.button, 14);
    expect(BorhanRadius.sheet, 26);
    expect(BorhanSpace.cardGap, 12);
    expect(BorhanSpace.cardPadding, 16);
    expect(BorhanTouch.button, 52);
    expect(BorhanTouch.filter, 44);
    expect(BorhanTouch.bottomNav, 56);
    expect(BorhanTouch.field, inInclusiveRange(52, 54));
    expect(
      BorhanMotion.entry,
      lessThanOrEqualTo(const Duration(milliseconds: 300)),
    );
    expect(BorhanMotion.shimmer, const Duration(milliseconds: 1300));
  });

  testWidgets('buttons are 52 tall, filter chip 44, tab bar 56 with labels', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        Column(
          children: [
            AppButton.primary(label: 'ابدأ', onPressed: () {}),
            AppButton.danger(label: 'أيوه احذف', onPressed: () {}),
            Row(
              children: [
                AppFilterChip(label: 'الكل', selected: true, onTap: () {}),
              ],
            ),
            const Spacer(),
            BorhanTabBar(
              items: const [
                BorhanTabItem(label: 'الرئيسية', icon: Icons.home_rounded),
                BorhanTabItem(
                  label: 'نتائجي',
                  icon: Icons.emoji_events_outlined,
                ),
                BorhanTabItem(
                  label: 'حسابي',
                  icon: Icons.person_outline_rounded,
                ),
              ],
              index: 0,
              onChanged: (_) {},
            ),
          ],
        ),
      ),
    );
    expect(tester.getSize(find.byType(AppButton).first).height, 52);
    expect(tester.getSize(find.byType(AppFilterChip)).height, 44);
    expect(tester.getSize(find.byType(BorhanTabBar)).height, 56);
    expect(find.text('الرئيسية'), findsOneWidget);
    expect(find.text('نتائجي'), findsOneWidget);
    expect(find.text('حسابي'), findsOneWidget);
  });

  testWidgets('loading: gold spinner, message, 3 skeleton cards of 86', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const LoadingView()));
    expect(find.text('بنجهّز محاضراتك…'), findsOneWidget);
    final spinner = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(spinner.color, BorhanColors.light.gold);
    final cards = find.byWidgetPredicate(
      (w) => w is Container && w.constraints?.maxHeight == 86,
    );
    expect(cards, findsNWidgets(3));
  });

  testWidgets('error, empty, offline and success states', (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      _app(
        ErrorView(message: 'تعذر تحميل المحاضرات.', onRetry: () => retries++),
      ),
    );
    expect(find.text('⚠️'), findsOneWidget);
    expect(find.text('حصلت مشكلة صغيرة'), findsOneWidget);
    expect(find.text('تعذر تحميل المحاضرات.'), findsOneWidget);
    await tester.tap(find.text('حاول تاني'));
    expect(retries, 1);

    await tester.pumpWidget(
      _app(EmptyStateView(actionLabel: 'أضف محاضرة', onAction: () {})),
    );
    expect(find.text('📭'), findsOneWidget);
    expect(find.text('لسه مفيش محاضرات هنا'), findsOneWidget);
    expect(find.byType(AppButton), findsOneWidget);

    await tester.pumpWidget(_app(OfflineStateView(onRetry: () {})));
    expect(find.text('📴'), findsOneWidget);
    expect(find.text('مفيش نت دلوقتي'), findsOneWidget);

    await tester.pumpWidget(
      _app(
        SuccessStateView(
          title: 'تمام، اتحفظ',
          actionLabel: 'كمّل',
          onAction: () {},
        ),
      ),
    );
    expect(find.text('🎉'), findsOneWidget);
    expect(find.text('تمام، اتحفظ'), findsOneWidget);
  });

  testWidgets('delete confirm sheet: unified text, cancel and confirm', (
    tester,
  ) async {
    bool? result;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => AppButton.primary(
            label: 'احذف',
            onPressed: () async {
              result = await showBorhanDeleteConfirm(
                context,
                target: 'محاضرة الفيزياء',
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('احذف'));
    await tester.pumpAndSettle();
    expect(find.text('متأكد إنك عايز تحذف؟'), findsOneWidget);
    expect(
      find.text('هتحذف محاضرة الفيزياء نهائيًا، ومش هتقدر ترجّعه بعد كده'),
      findsOneWidget,
    );
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(result, isFalse);

    await tester.tap(find.text('احذف'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أيوه احذف'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('weak connection banner, status badge and field error below', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const WeakConnectionBanner(),
            const SizedBox(height: 12),
            const Row(
              children: [
                StatusBadge(label: 'مقفولة', status: BorhanStatus.locked),
                SizedBox(width: 8),
                StatusBadge(label: 'خلصت', status: BorhanStatus.success),
              ],
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: controller,
              labelText: 'كود التفعيل',
              errorText: 'الكود ده مش موجود، راجعه وحاول تاني',
            ),
          ],
        ),
      ),
    );
    expect(find.text('النت ضعيف شوية، استنى لحظة…'), findsOneWidget);
    expect(find.text('مقفولة'), findsOneWidget);
    expect(find.text('خلصت'), findsOneWidget);
    final fieldBottom = tester.getBottomLeft(find.byType(TextField)).dy;
    final errorTop = tester
        .getTopLeft(find.text('الكود ده مش موجود، راجعه وحاول تاني'))
        .dy;
    expect(errorTop, greaterThanOrEqualTo(fieldBottom));
    expect(
      tester.getSize(find.byType(TextField)).height,
      greaterThanOrEqualTo(52),
    );
  });

  testWidgets('entry motion is skipped when animations are disabled', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const BorhanEntry(child: Text('أهلًا'))));
    expect(
      find.descendant(
        of: find.byType(BorhanEntry),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );
    expect(find.text('أهلًا'), findsOneWidget);
  });

  for (final brightness in [Brightness.light, Brightness.dark]) {
    final suffix = brightness == Brightness.dark ? 'dark' : 'light';
    testWidgets('visual states golden $suffix', (tester) async {
      await _loadCairo();
      tester.view.physicalSize = const Size(1080, 2160);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _app(
          const Column(
            children: [
              WeakConnectionBanner(),
              Expanded(child: LoadingView()),
            ],
          ),
          brightness: brightness,
        ),
      );
      // فريم بعد بداية اللفة عشان الـ Spinner يبان قوس مش نقطة.
      await tester.pump(const Duration(milliseconds: 700));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/visual_loading_$suffix.png'),
      );

      await tester.pumpWidget(
        _app(
          ErrorView(message: 'تعذر تحميل المحاضرات.', onRetry: () {}),
          brightness: brightness,
        ),
      );
      await tester.pump();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/visual_error_$suffix.png'),
      );

      await tester.pumpWidget(
        _app(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              const Row(
                children: [
                  StatusBadge(label: 'مقفولة', status: BorhanStatus.locked),
                  SizedBox(width: 8),
                  StatusBadge(label: 'خلصت', status: BorhanStatus.success),
                  SizedBox(width: 8),
                  StatusBadge(label: 'قربت تخلص', status: BorhanStatus.warning),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  AppFilterChip(label: 'الكل', selected: true, onTap: () {}),
                  const SizedBox(width: 8),
                  AppFilterChip(label: 'الجديد', selected: false, onTap: () {}),
                ],
              ),
              const Spacer(),
              BorhanDeleteConfirmSheet(
                target: 'محاضرة الفيزياء',
                onCancel: () {},
                onConfirm: () {},
              ),
              BorhanTabBar(
                items: const [
                  BorhanTabItem(label: 'الرئيسية', icon: Icons.home_rounded),
                  BorhanTabItem(
                    label: 'نتائجي',
                    icon: Icons.emoji_events_outlined,
                  ),
                  BorhanTabItem(
                    label: 'حسابي',
                    icon: Icons.person_outline_rounded,
                  ),
                ],
                index: 0,
                onChanged: (_) {},
              ),
            ],
          ),
          brightness: brightness,
        ),
      );
      await tester.pump();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/visual_system_$suffix.png'),
      );
    });
  }
}
