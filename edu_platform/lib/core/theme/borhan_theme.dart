/// برهان — هوية التطبيق (النسخة المعتمدة).
///
/// ملف واحد فيه كل التوكنز: الألوان (فاتح + دارك)، الأنصاف الأقطار، المسافات،
/// سلّم الخط Cairo، وثيمين جاهزين. مفيش أي شبكة ولا خطوط من برّه التطبيق.
///
/// الاستخدام في `lib/app.dart`:
/// ```dart
/// theme: BorhanTheme.light,
/// darkTheme: BorhanTheme.dark,
/// themeMode: ThemeMode.system,
/// ```
library;

import 'package:material_ui/material_ui.dart';

/// ألوان الوضع الواحد (فاتح أو دارك). نفس الأسماء في الوضعين.
class BorhanTokens {
  const BorhanTokens({
    required this.brightness,
    required this.page,
    required this.pageBottom,
    required this.card,
    required this.cardHigh,
    required this.inset,
    required this.control,
    required this.controlBorder,
    required this.ink,
    required this.muted,
    required this.faint,
    required this.blue,
    required this.blueSoft,
    required this.gold,
    required this.goldDeep,
    required this.goldInk,
    required this.hairline,
    required this.success,
    required this.warning,
    required this.danger,
    required this.locked,
    required this.tabbar,
    required this.onBlue,
  });

  final Brightness brightness;

  /// خلفية الشاشة (تدرّج من page إلى pageBottom).
  final Color page;
  final Color pageBottom;

  /// سطح الكارت.
  final Color card;

  /// سطح مرتفع داخل الكارت (أيقونة، زر ثانوي).
  final Color cardHigh;

  /// سطح الغائر: خانات الإدخال والشرائح.
  final Color inset;

  /// سطح الأزرار الثانوية والأشياء اللي بتتقري كزر مش كخانة إدخال.
  /// في الوضع الداكن لازم يبان فوق الكارت، فمش هو نفس `inset`.
  final Color control;

  /// حدود السطح الثانوي.
  final Color controlBorder;

  /// لون النص الأساسي.
  final Color ink;
  final Color muted;
  final Color faint;

  /// لون العنصر المميّز (الأزرق): الأيقونة النشطة، الروابط، التقدّم.
  final Color blue;
  final Color blueSoft;

  /// الذهبي: الزر الأساسي واللمسة الواحدة.
  final Color gold;
  final Color goldDeep;
  final Color goldInk;

  /// خط فاصل رقيق.
  final Color hairline;

  final Color success;

  /// تحذير: ضعف نت، تنبيه قبل ما يبقى خطأ.
  final Color warning;
  final Color danger;

  /// مقفول/غير متاح: محاضرة لسه ما اتفتحتش، عنصر معطّل.
  final Color locked;

  /// خلفية شريط التابات.
  final Color tabbar;

  /// النص/الأيقونة فوق الأزرق.
  final Color onBlue;
}

const BorhanTokens _lightTokens = BorhanTokens(
  brightness: Brightness.light,
  page: Color(0xFFF8F7F2),
  pageBottom: Color(0xFFEFEEE7),
  card: Color(0xFFFFFFFF),
  cardHigh: Color(0xFFFFFFFF),
  inset: Color(0xFFF1EFE8),
  control: Color(0xFFF1EFE8),
  controlBorder: Color(0x1714121A),
  ink: Color(0xFF16151B),
  muted: Color(0xFF6D6B77),
  faint: Color(0xFF9B99A4),
  blue: Color(0xFF123A75),
  blueSoft: Color(0x14123A75),
  gold: Color(0xFFDFAC5C),
  goldDeep: Color(0xFFB07E28),
  goldInk: Color(0xFF1A1206),
  hairline: Color(0x1714121A),
  success: Color(0xFF0E7C4A),
  warning: Color(0xFFB45309),
  danger: Color(0xFFB42318),
  locked: Color(0xFF74727F),
  tabbar: Color(0xFFFFFFFF),
  onBlue: Color(0xFFFFFFFF),
);

const BorhanTokens _darkTokens = BorhanTokens(
  brightness: Brightness.dark,
  page: Color(0xFF15151B),
  pageBottom: Color(0xFF0A0A0E),
  card: Color(0xFF1D1D26),
  cardHigh: Color(0xFF212129),
  inset: Color(0xFF101015),
  // Visible on the dark card (#191921) and page (#15151B): the old grey was
  // the same tone as the background, which is why secondary buttons vanished.
  control: Color(0xFF2A2A34),
  controlBorder: Color(0x33FFFFFF),
  ink: Color(0xFFF5F3F0),
  muted: Color(0xFF9E9CA9),
  faint: Color(0xFF74727F),
  blue: Color(0xFF8FB0F5),
  blueSoft: Color(0x1F8FB0F5),
  gold: Color(0xFFE5B166),
  goldDeep: Color(0xFFDCA24A),
  goldInk: Color(0xFF17120A),
  hairline: Color(0x14FFFFFF),
  success: Color(0xFF5FD3A0),
  warning: Color(0xFFF5B04C),
  danger: Color(0xFFF08A80),
  locked: Color(0xFF9E9CA9),
  tabbar: Color(0xFF0E0E12),
  onBlue: Color(0xFF0A0A0E),
);

abstract final class BorhanColors {
  static const BorhanTokens light = _lightTokens;
  static const BorhanTokens dark = _darkTokens;

  /// توكنز الوضع الحالي.
  static BorhanTokens of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

/// أنصاف الأقطار المستخدمة في التصميم المعتمد.
abstract final class BorhanRadius {
  static const double tile = 12.0;

  /// انحناء الزر المعتمد.
  static const double button = 14.0;
  static const double field = 16.0;

  /// انحناء الكارت المعتمد.
  static const double card = 20.0;

  /// انحناء الـ Bottom Sheet المعتمد (تأكيد الحذف وغيره).
  static const double sheet = 26.0;

  /// الشارة والفلاتر دائرية بالكامل.
  static const double pill = 999.0;
}

/// شبكة المسافات (مضاعفات 4).
abstract final class BorhanSpace {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 20.0;
  static const double xxl = 24.0;
  static const double section = 28.0;

  /// المسافة بين كارت وكارت.
  static const double cardGap = 12.0;

  /// الحشو الداخلي للكارت.
  static const double cardPadding = 16.0;
}

/// أقل مقاسات لمس معتمدة، عشان الإصبع ما يغلطش.
abstract final class BorhanTouch {
  /// زر أساسي/ثانوي.
  static const double button = 52.0;

  /// شريحة فلتر.
  static const double filter = 44.0;

  /// شريط التنقل السفلي (من غير مساحة الأمان اللي تحته).
  static const double bottomNav = 56.0;

  /// خانة إدخال (52–54؛ بناخد 54 عشان النص يتنفس).
  static const double field = 54.0;
}

/// حركة الدخول الخفيفة: عمرها ما تعدّي 0.3 ثانية، وبتقف مع تقليل الحركة
/// (الويدجت `BorhanEntry` هي اللي بتحترم إعداد الجهاز).
abstract final class BorhanMotion {
  static const Duration entry = Duration(milliseconds: 280);
  static const Curve entryCurve = Curves.easeOutCubic;

  /// لمعة الـ Skeleton ونبضة نقطة ضعف النت.
  static const Duration shimmer = Duration(milliseconds: 1300);
}

/// سلّم الخط Cairo المعتمد: 22 / 16 / 14 / 12 بس، مفيش مقاسات تانية.
/// الأسماء القديمة زي ما هي عشان الشاشات الموجودة ما تتكسرش.
abstract final class BorhanType {
  static const String family = 'Cairo';

  static const TextStyle hero = TextStyle(
    fontFamily: family,
    fontSize: 22,
    fontWeight: FontWeight.w900,
    height: 1.15,
  );
  static const TextStyle figure = TextStyle(
    fontFamily: family,
    fontSize: 22,
    fontWeight: FontWeight.w900,
    height: 1.15,
  );
  static const TextStyle screenTitle = TextStyle(
    fontFamily: family,
    fontSize: 22,
    fontWeight: FontWeight.w800,
    height: 1.25,
  );
  static const TextStyle section = TextStyle(
    fontFamily: family,
    fontSize: 16,
    fontWeight: FontWeight.w800,
    height: 1.25,
  );
  static const TextStyle cardTitle = TextStyle(
    fontFamily: family,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 1.35,
  );
  static const TextStyle body = TextStyle(
    fontFamily: family,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.5,
  );
  static const TextStyle bodySmall = TextStyle(
    fontFamily: family,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.5,
  );
  static const TextStyle secondary = TextStyle(
    fontFamily: family,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.5,
  );
  static const TextStyle caption = TextStyle(
    fontFamily: family,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );
  static const TextStyle chip = TextStyle(
    fontFamily: family,
    fontSize: 12,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );
  static const TextStyle button = TextStyle(
    fontFamily: family,
    fontSize: 16,
    fontWeight: FontWeight.w800,
    height: 1.2,
  );
  static const TextStyle tab = TextStyle(
    fontFamily: family,
    fontSize: 12,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );

  /// TextTheme بأدوار Material، مبنية على نفس المقاسات.
  static TextTheme textTheme(Color ink, Color muted) => TextTheme(
    displayLarge: hero.copyWith(color: ink),
    displayMedium: figure.copyWith(color: ink),
    headlineMedium: screenTitle.copyWith(color: ink),
    headlineSmall: section.copyWith(color: ink),
    titleLarge: section.copyWith(color: ink),
    titleMedium: cardTitle.copyWith(color: ink),
    titleSmall: cardTitle.copyWith(fontSize: 14, color: ink),
    bodyLarge: body.copyWith(color: ink),
    bodyMedium: bodySmall.copyWith(color: ink),
    bodySmall: secondary.copyWith(color: muted),
    labelLarge: button.copyWith(color: ink),
    labelMedium: caption.copyWith(color: muted),
    labelSmall: chip.copyWith(color: muted),
  );
}

abstract final class BorhanTheme {
  static ThemeData get light => _build(BorhanColors.light);
  static ThemeData get dark => _build(BorhanColors.dark);

  static ThemeData _build(BorhanTokens t) {
    final bool isDark = t.brightness == Brightness.dark;
    final ColorScheme scheme = ColorScheme(
      brightness: t.brightness,
      primary: t.blue,
      onPrimary: t.onBlue,
      secondary: t.gold,
      onSecondary: t.goldInk,
      error: t.danger,
      onError: isDark ? const Color(0xFF0A0A0E) : const Color(0xFFFFFFFF),
      surface: t.card,
      onSurface: t.ink,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: t.brightness,
      colorScheme: scheme,
      fontFamily: BorhanType.family,
      scaffoldBackgroundColor: t.page,
      canvasColor: t.page,
      dividerColor: t.hairline,
      textTheme: BorhanType.textTheme(t.ink, t.muted),
      appBarTheme: AppBarTheme(
        backgroundColor: t.page,
        foregroundColor: t.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: t.ink, size: 22),
        titleTextStyle: BorhanType.section.copyWith(color: t.ink),
      ),
      cardTheme: CardThemeData(
        color: t.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BorhanRadius.card),
          side: BorderSide(color: t.hairline),
        ),
      ),
      // One field style for the whole app. The floating label needs a gap in
      // the border wide enough to hold it and a label style small enough to sit
      // in that gap: without both, a filled field draws its label across the top
      // line and the text becomes unreadable.
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: t.inset,
        isDense: false,
        constraints: const BoxConstraints(minHeight: BorhanTouch.field),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        helperStyle: BorhanType.secondary.copyWith(color: t.muted),
        // رسالة الخطأ تحت الخانة بلغة بسيطة، بنفس مقاس التسمية الصغيرة.
        errorStyle: BorhanType.secondary.copyWith(color: t.danger),
        hintStyle: BorhanType.bodySmall.copyWith(color: t.faint),
        labelStyle: BorhanType.bodySmall.copyWith(color: t.muted),
        floatingLabelStyle: BorhanType.caption.copyWith(
          color: t.muted,
          height: 1,
        ),
        floatingLabelBehavior: FloatingLabelBehavior.auto,
        prefixIconColor: t.muted,
        suffixIconColor: t.muted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BorhanRadius.field),
          borderSide: BorderSide(color: t.hairline),
          gapPadding: 6,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BorhanRadius.field),
          borderSide: BorderSide(color: t.hairline),
          gapPadding: 6,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BorhanRadius.field),
          borderSide: BorderSide(color: t.blue, width: 1.5),
          gapPadding: 6,
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BorhanRadius.field),
          borderSide: BorderSide(color: t.danger),
          gapPadding: 6,
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BorhanRadius.field),
          borderSide: BorderSide(color: t.danger, width: 1.5),
          gapPadding: 6,
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BorhanRadius.field),
          borderSide: BorderSide(color: t.hairline),
          gapPadding: 6,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: t.gold,
          foregroundColor: t.goldInk,
          disabledBackgroundColor: t.control,
          disabledForegroundColor: t.muted,
          // 52 tall as specified, but not infinite wide: Size.fromHeight sets
          // an infinite minimum width, and a button inside a Row then has no
          // width to lay out and the screen fails.
          minimumSize: const Size(64, BorhanTouch.button),
          elevation: 0,
          textStyle: BorhanType.button,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(BorhanRadius.button),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: t.ink,
          // A secondary button has to read as a button in both modes. The
          // field surface (inset) is deliberately invisible in dark, so the
          // button takes the control surface and a visible edge instead.
          backgroundColor: t.control,
          side: BorderSide(color: t.controlBorder),
          // 52 tall as specified, but not infinite wide: Size.fromHeight sets
          // an infinite minimum width, and a button inside a Row then has no
          // width to lay out and the screen fails.
          minimumSize: const Size(64, BorhanTouch.button),
          textStyle: BorhanType.button,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(BorhanRadius.button),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: t.blue,
          minimumSize: const Size(64, BorhanTouch.filter),
          textStyle: BorhanType.bodySmall.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size.square(BorhanTouch.filter),
        ),
      ),
      // كل Bottom Sheet بنفس الانحناء المعتمد 26، بما فيها تأكيد الحذف.
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: t.faint,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(BorhanRadius.sheet),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BorhanRadius.card),
        ),
        titleTextStyle: BorhanType.screenTitle.copyWith(color: t.ink),
        contentTextStyle: BorhanType.bodySmall.copyWith(color: t.muted),
      ),
      // الفلاتر دائرية ولمسها 44 على الأقل.
      chipTheme: ChipThemeData(
        backgroundColor: t.inset,
        selectedColor: t.blueSoft,
        disabledColor: t.inset,
        side: BorderSide(color: t.hairline),
        shape: const StadiumBorder(),
        labelStyle: BorhanType.bodySmall.copyWith(color: t.ink),
        secondaryLabelStyle: BorhanType.bodySmall.copyWith(color: t.blue),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        showCheckmark: false,
      ),
      iconTheme: IconThemeData(color: t.ink, size: 22),
      dividerTheme: DividerThemeData(color: t.hairline, thickness: 1, space: 1),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? t.cardHigh : t.ink,
        contentTextStyle: BorhanType.bodySmall.copyWith(
          color: isDark ? t.ink : t.page,
        ),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BorhanRadius.tile),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        // الـ Spinner ذهبي في المعاينة المعتمدة.
        color: t.gold,
        linearTrackColor: t.hairline,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: t.muted,
        textColor: t.ink,
        titleTextStyle: BorhanType.cardTitle.copyWith(color: t.ink),
        subtitleTextStyle: BorhanType.secondary.copyWith(color: t.muted),
      ),
    );
  }
}

/// خلفية الشاشة: تدرّج هادي من page إلى pageBottom.
BoxDecoration borhanPageDecoration(BorhanTokens t) => BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[t.page, t.pageBottom],
  ),
);

/// عنصر في شريط التابات.
class BorhanTabItem {
  const BorhanTabItem({required this.label, required this.icon});

  final String label;
  final IconData icon;
}

/// شريط التابات بالأدوار: أول عنصر بيقع على اليمين في الواجهة العربية.
/// الارتفاع 56 + مساحة الأمان تحت، واسم واضح تحت كل أيقونة، واللمس على
/// ارتفاع الشريط كله مش على الأيقونة بس.
class BorhanTabBar extends StatelessWidget {
  const BorhanTabBar({
    super.key,
    required this.items,
    required this.index,
    required this.onChanged,
  });

  final List<BorhanTabItem> items;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final BorhanTokens t = BorhanColors.of(context);
    final double bottom = MediaQuery.of(context).padding.bottom;

    return Container(
      color: t.tabbar,
      padding: EdgeInsets.only(bottom: bottom),
      child: SizedBox(
        // 56 بالظبط شاملة الخط الفاصل اللي فوق.
        height: BorhanTouch.bottomNav,
        child: Column(
          children: [
            Container(height: 1, color: t.hairline),
            Expanded(
              child: Row(
                children: <Widget>[
                  for (int i = 0; i < items.length; i++)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: i == index,
                        label: items[i].label,
                        child: InkWell(
                          onTap: () => onChanged(i),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Container(
                                height: 28,
                                width: 54,
                                decoration: BoxDecoration(
                                  color: i == index
                                      ? t.blueSoft
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(
                                    BorhanRadius.tile,
                                  ),
                                ),
                                child: Icon(
                                  items[i].icon,
                                  size: 22,
                                  color: i == index ? t.blue : t.muted,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                items[i].label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BorhanType.tab.copyWith(
                                  color: i == index ? t.blue : t.muted,
                                  fontWeight: i == index
                                      ? FontWeight.w800
                                      : FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
