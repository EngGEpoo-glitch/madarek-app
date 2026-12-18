import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// شعار برهان: الكتاب الأصلي من أول لوجو — صفحات بيضا، صح دهبية تخينة،
/// ونجمة المعرفة فوق.
///
/// الألوان اختيارية؛ لو مش ممررة بتتأقلم مع وضع الثيم (الغلاف والصح
/// بيفتحوا ويلمعوا في الدارك، وبيهدوا في الفاتح).
abstract final class BorhanLogoColors {
  static const Color navy = Color(0xFF2B1B69);
  static const Color violet = Color(0xFF5B4DFF);
  static const Color gold = Color(0xFFFFC857);
  static const Color cream = Color(0xFFFFFFFF);
}

class _Palette {
  const _Palette({
    required this.cover,
    required this.coverDark,
    required this.pageLeft,
    required this.pageRight,
    required this.gold,
    required this.goldLight,
    required this.isDark,
  });

  final Color cover;
  final Color coverDark;
  final Color pageLeft;
  final Color pageRight;
  final Color gold;
  final Color goldLight;
  final bool isDark;

  static _Palette resolve(
    BuildContext context, {
    Color? navy,
    Color? gold,
    Color? cream,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseCover = navy ?? BorhanLogoColors.navy;
    final baseGold = gold ?? BorhanLogoColors.gold;
    return _Palette(
      cover: isDark
          ? Color.lerp(baseCover, BorhanLogoColors.violet, 0.45)!
          : baseCover,
      coverDark: Color.lerp(baseCover, Colors.black, 0.35)!,
      pageLeft: cream ?? Colors.white,
      pageRight: Color.lerp(
        cream ?? Colors.white,
        BorhanLogoColors.violet,
        isDark ? 0.18 : 0.12,
      )!,
      gold: isDark
          ? Color.lerp(baseGold, Colors.white, 0.12)!
          : Color.lerp(baseGold, const Color(0xFFFF9E2C), 0.25)!,
      goldLight: const Color(0xFFFFF0B8),
      isDark: isDark,
    );
  }
}

/// الشعار الثابت: كتاب مفتوح وصح دهبية ونجمة المعرفة.
class BorhanLogo extends StatelessWidget {
  const BorhanLogo({
    super.key,
    this.size = 96,
    this.navy,
    this.gold,
    this.cream,
    this.semanticLabel = 'شعار برهان',
  });

  final double size;
  final Color? navy;
  final Color? gold;
  final Color? cream;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final logo = CustomPaint(
      size: Size.square(size),
      painter: _BorhanLogoPainter(
        palette: _Palette.resolve(
          context,
          navy: navy,
          gold: gold,
          cream: cream,
        ),
      ),
    );
    final label = semanticLabel;
    if (label == null) return ExcludeSemantics(child: logo);
    return Semantics(label: label, image: true, child: logo);
  }
}

/// شعار برهان المتحرك لشاشة الدخول، على ٣ مراحل زي النموذج المعتمد:
/// 1. الكتاب المقفول ينزل من فوق ويتخبط في نص الشاشة كأنه نزل على
///    أرضية (انضغاط واهتزاز بسيط وظل بيقوى مع الهبوط).
/// 2. يتفتح صفحتين يمين وشمال فيبقى كتاب مفتوح.
/// 3. علامة الصح التخينة تنزل عليه وتترسم، ونجمة المعرفة تلمع فوق.
///
/// لو تقليل الحركة مفعّل، بيظهر في حالته النهائية فورًا.
class BorhanAnimatedLogo extends StatefulWidget {
  const BorhanAnimatedLogo({
    super.key,
    this.size = 120,
    this.navy,
    this.gold,
    this.cream,
    this.duration = const Duration(milliseconds: 3100),
    this.onCompleted,
    this.semanticLabel = 'شعار برهان',
  });

  final double size;
  final Color? navy;
  final Color? gold;
  final Color? cream;
  final Duration duration;
  final VoidCallback? onCompleted;
  final String? semanticLabel;

  @override
  State<BorhanAnimatedLogo> createState() => _BorhanAnimatedLogoState();
}

class _BorhanAnimatedLogoState extends State<BorhanAnimatedLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  /// سقوط الكتاب المقفول وخبطته: تسارع لتحت، انضغاط عند اللمس،
  /// وارتداد صغير قبل الاستقرار.
  late final Animation<double> _fall;
  late final Animation<double> _open;
  late final Animation<double> _checkDrop;
  late final Animation<double> _checkDraw;
  late final Animation<double> _sparkle;
  late final Animation<double> _dust;
  late final Animation<double> _flip;
  late final Animation<double> _ring;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _fall = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0, 0.38, curve: Curves.easeInQuad),
    );
    _open = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.40, 0.70, curve: Curves.easeOutBack),
    );
    _checkDrop = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.72, 0.94, curve: Curves.easeOutBack),
    );
    _checkDraw = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.72, 0.90, curve: Curves.easeOutCubic),
    );
    _sparkle = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.84, 0.97, curve: Curves.easeOutBack),
    );
    // غبار الخبطة بيطلع لحظة الهبوط ويختفي.
    _dust = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.24, 0.50, curve: Curves.easeOutCubic),
    );
    // صفحة بتتقلب بعد الفتح.
    _flip = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.47, 0.79, curve: Curves.easeInOutCubic),
    );
    // حلقات نور حوالين اللوجو مع نزول الصح.
    _ring = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.68, 1, curve: Curves.easeOutCubic),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      _controller.value = 1;
      _notifyCompleted();
    } else {
      _controller.forward().whenComplete(_notifyCompleted);
    }
  }

  void _notifyCompleted() {
    final onCompleted = widget.onCompleted;
    if (onCompleted == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) onCompleted();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = _Palette.resolve(
      context,
      navy: widget.navy,
      gold: widget.gold,
      cream: widget.cream,
    );
    final logo = RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final fall = _fall.value.clamp(0.0, 1.0);
          // الخبطة: بعد ما يوصل (fall=1) انضغاط سريع وارتداد،
          // محسوب من تقدم الفتح في أوله.
          final thud =
              math.sin(_open.value.clamp(0.0, 1.0) * math.pi) *
              (1 - _open.value.clamp(0.0, 1.0));
          return CustomPaint(
            size: Size.square(widget.size),
            painter: _BorhanLogoPainter(
              palette: palette,
              fallProgress: fall,
              thud: thud,
              openProgress: _open.value.clamp(0, 1),
              checkProgress: _checkDraw.value.clamp(0, 1),
              checkOffsetY: (1 - _checkDrop.value.clamp(0.0, 1.2)) * -0.34,
              checkScale: 0.65 + 0.35 * _checkDrop.value.clamp(0.0, 1.0),
              checkOpacity: _checkDraw.value > 0 ? 1 : 0,
              sparkleProgress: _sparkle.value,
              dustProgress: _dust.value,
              flipProgress: _flip.value,
              ringProgress: _ring.value,
            ),
          );
        },
      ),
    );
    final label = widget.semanticLabel;
    if (label == null) return ExcludeSemantics(child: logo);
    return Semantics(label: label, image: true, child: logo);
  }
}

/// بيرسم الكتاب والصح والنجمة بإحداثيات نسبية (0..1) مطابقة لأول لوجو
/// (viewBox 240): الصفحات البيضا والصح الدهبية التخينة ونجمة المعرفة.
class _BorhanLogoPainter extends CustomPainter {
  const _BorhanLogoPainter({
    required this.palette,
    this.fallProgress = 1,
    this.thud = 0,
    this.openProgress = 1,
    this.checkProgress = 1,
    this.checkOffsetY = 0,
    this.checkScale = 1,
    this.checkOpacity = 1,
    this.sparkleProgress = 1,
    this.dustProgress = 1,
    this.flipProgress = 1,
    this.ringProgress = 1,
  });

  final _Palette palette;
  final double fallProgress;
  final double thud;
  final double openProgress;
  final double checkProgress;
  final double checkOffsetY;
  final double checkScale;
  final double checkOpacity;
  final double sparkleProgress;
  final double dustProgress;
  final double flipProgress;
  final double ringProgress;

  Offset _p(double x, double y) => Offset(x / 240, y / 240);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    canvas.translate((size.width - s) / 2, (size.height - s) / 2);
    canvas.scale(s);

    if (palette.isDark) _paintGlow(canvas);
    _paintShadow(canvas);

    canvas.save();
    // السقوط والخبطة حوالين قاعدة الكتاب.
    final dropY = (1 - fallProgress) * -1.05;
    canvas.translate(0.5, 0.84 + dropY);
    // ميل بسيط وهو نازل بيتصلح قبل الخبطة.
    canvas.rotate((1 - fallProgress) * -0.07);
    canvas.scale(1 + 0.06 * thud, 1 - 0.12 * thud);
    canvas.translate(-0.5, -0.84);

    if (openProgress < 0.98) _paintClosedCover(canvas);
    if (openProgress > 0.02) {
      _paintPages(canvas);
      _paintFlippingPage(canvas);
      _paintSpine(canvas);
    }
    canvas.restore();

    _paintCheck(canvas);
    _paintSparkle(canvas);
  }

  void _paintGlow(Canvas canvas) {
    final paint = Paint()
      ..shader =
          RadialGradient(
            colors: [
              palette.gold.withValues(alpha: 0.30),
              palette.gold.withValues(alpha: 0),
            ],
          ).createShader(
            Rect.fromCircle(center: const Offset(0.5, 0.52), radius: 0.52),
          );
    canvas.drawCircle(const Offset(0.5, 0.52), 0.52, paint);
  }

  void _paintShadow(Canvas canvas) {
    final landed = fallProgress.clamp(0.0, 1.0);
    final paint = Paint()
      ..color = Colors.black.withValues(alpha: 0.10 + 0.22 * landed);
    canvas.drawOval(
      Rect.fromCenter(
        center: _p(120, 202),
        width: (0.35 + 0.33 * landed),
        height: 0.055,
      ),
      paint,
    );
  }

  /// الكتاب المقفول قبل ما يتفتح: غلاف بنفسجي وكعب وخطوط دهبية.
  void _paintClosedCover(Canvas canvas) {
    final fade = (1 - openProgress * 2.2).clamp(0.0, 1.0);
    if (fade <= 0) return;
    final rect = RRect.fromRectAndRadius(
      Rect.fromPoints(_p(76, 58), _p(164, 186)),
      const Radius.circular(10 / 240),
    );
    final fill = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          BorhanLogoColors.violet.withValues(alpha: fade),
          palette.cover.withValues(alpha: fade),
        ],
      ).createShader(rect.outerRect);
    canvas.drawRRect(rect, fill);
    final spine = Paint()
      ..color = palette.coverDark.withValues(alpha: 0.55 * fade);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromPoints(_p(76, 58), _p(90, 186)),
        const Radius.circular(7 / 240),
      ),
      spine,
    );
    final lines = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6 / 240
      ..strokeCap = StrokeCap.round
      ..color = palette.gold.withValues(alpha: 0.85 * fade);
    canvas.drawLine(_p(104, 92), _p(142, 92), lines);
    canvas.drawLine(_p(104, 110), _p(142, 110), lines);
    canvas.drawLine(_p(104, 128), _p(128, 128), lines);
  }

  Path _pagePath(bool left) {
    final spread = openProgress.clamp(0.0, 1.0);
    Offset pt(double x, double y) {
      // الصفحة بتتفتح من الكعب: وهي مقفولة مضغوطة عنده، وبتتفرد لبره.
      final dx = 120 + (x - 120) * spread;
      return _p(dx, y);
    }

    final path = Path();
    if (left) {
      path
        ..moveTo(pt(120, 94).dx, pt(120, 94).dy)
        ..cubicTo(
          pt(99, 72).dx,
          pt(99, 72).dy,
          pt(68, 63).dx,
          pt(68, 63).dy,
          pt(42, 72).dx,
          pt(42, 72).dy,
        )
        ..lineTo(pt(42, 168).dx, pt(42, 168).dy)
        ..cubicTo(
          pt(68, 159).dx,
          pt(68, 159).dy,
          pt(99, 168).dx,
          pt(99, 168).dy,
          pt(120, 189).dx,
          pt(120, 189).dy,
        )
        ..close();
    } else {
      path
        ..moveTo(pt(120, 94).dx, pt(120, 94).dy)
        ..cubicTo(
          pt(141, 72).dx,
          pt(141, 72).dy,
          pt(172, 63).dx,
          pt(172, 63).dy,
          pt(198, 72).dx,
          pt(198, 72).dy,
        )
        ..lineTo(pt(198, 168).dx, pt(198, 168).dy)
        ..cubicTo(
          pt(172, 159).dx,
          pt(172, 159).dy,
          pt(141, 168).dx,
          pt(141, 168).dy,
          pt(120, 189).dx,
          pt(120, 189).dy,
        )
        ..close();
    }
    return path;
  }

  void _paintPages(Canvas canvas) {
    canvas.drawPath(_pagePath(true), Paint()..color = palette.pageLeft);
    canvas.drawPath(_pagePath(false), Paint()..color = palette.pageRight);
    // سطور خفيفة على الصفحات.
    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6 / 240
      ..strokeCap = StrokeCap.round
      ..color = BorhanLogoColors.violet.withValues(
        alpha: 0.20 * openProgress.clamp(0.0, 1.0),
      );
    final spread = openProgress.clamp(0.0, 1.0);
    Offset pt(double x, double y) => _p(120 + (x - 120) * spread, y);
    final leftLine = Path()
      ..moveTo(pt(62, 94).dx, pt(62, 94).dy)
      ..cubicTo(
        pt(78, 89).dx,
        pt(78, 89).dy,
        pt(94, 93).dx,
        pt(94, 93).dy,
        pt(107, 103).dx,
        pt(107, 103).dy,
      );
    final rightLine = Path()
      ..moveTo(pt(133, 103).dx, pt(133, 103).dy)
      ..cubicTo(
        pt(146, 93).dx,
        pt(146, 93).dy,
        pt(162, 89).dx,
        pt(162, 89).dy,
        pt(178, 94).dx,
        pt(178, 94).dy,
      );
    canvas.drawPath(leftLine, linePaint);
    canvas.drawPath(rightLine, linePaint);
  }

  void _paintSpine(Canvas canvas) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6 / 240
      ..strokeCap = StrokeCap.round
      ..color = palette.cover;
    canvas.drawLine(_p(120, 96), _p(120, 186), paint);
  }

  /// صفحة بتتقلب من اليمين للشمال بعد ما الكتاب يتفتح.
  void _paintFlippingPage(Canvas canvas) {
    final progress = flipProgress.clamp(0.0, 1.0);
    if (progress <= 0 || progress >= 1) return;
    // cos بيحوّل التقليب لانضغاط أفقي حوالين الكعب، وبيعدي للشمال.
    final flip = math.cos(progress * math.pi);
    final alpha = progress > 0.85 ? (1 - progress) / 0.15 : 1.0;
    final path = Path();
    Offset pt(double x, double y) => _p(120 + (x - 120) * flip, y);
    path
      ..moveTo(pt(120, 94).dx, pt(120, 94).dy)
      ..cubicTo(
        pt(141, 72).dx,
        pt(141, 72).dy,
        pt(172, 63).dx,
        pt(172, 63).dy,
        pt(198, 72).dx,
        pt(198, 72).dy,
      )
      ..lineTo(pt(198, 168).dx, pt(198, 168).dy)
      ..cubicTo(
        pt(172, 159).dx,
        pt(172, 159).dy,
        pt(141, 168).dx,
        pt(141, 168).dy,
        pt(120, 189).dx,
        pt(120, 189).dy,
      )
      ..close();
    canvas.drawPath(
      path,
      Paint()..color = const Color(0xFFF4F1FF).withValues(alpha: alpha),
    );
  }

  void _paintCheck(Canvas canvas) {
    if (checkOpacity <= 0 || checkProgress <= 0) return;
    canvas.save();
    canvas.translate(0.5, 0.54 + checkOffsetY);
    canvas.scale(checkScale);
    canvas.translate(-0.5, -0.54);

    final full = Path()
      ..moveTo(_p(76, 134).dx, _p(76, 134).dy)
      ..lineTo(_p(107, 160).dx, _p(107, 160).dy)
      ..lineTo(_p(168, 94).dx, _p(168, 94).dy);
    final metric = full.computeMetrics().first;
    final drawn = metric.extractPath(
      0,
      metric.length * checkProgress.clamp(0.0, 1.0),
    );

    final goldPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13 / 240
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFFFFC53D).withValues(alpha: checkOpacity);
    canvas.drawPath(drawn, goldPaint);
    canvas.restore();
  }

  void _paintSparkle(Canvas canvas) {
    final progress = sparkleProgress.clamp(0.0, 1.0);
    if (progress <= 0) return;
    canvas.save();
    canvas.translate(0.5, 54 / 240);
    canvas.scale(progress);
    canvas.rotate((1 - progress) * -0.7);
    canvas.translate(-0.5, -54 / 240);
    final star = Path()
      ..moveTo(_p(120, 27).dx, _p(120, 27).dy)
      ..lineTo(_p(128.5, 45.5).dx, _p(128.5, 45.5).dy)
      ..lineTo(_p(147, 54).dx, _p(147, 54).dy)
      ..lineTo(_p(128.5, 62.5).dx, _p(128.5, 62.5).dy)
      ..lineTo(_p(120, 81).dx, _p(120, 81).dy)
      ..lineTo(_p(111.5, 62.5).dx, _p(111.5, 62.5).dy)
      ..lineTo(_p(93, 54).dx, _p(93, 54).dy)
      ..lineTo(_p(111.5, 45.5).dx, _p(111.5, 45.5).dy)
      ..close();
    canvas.drawPath(star, Paint()..color = palette.gold);
    canvas.drawCircle(
      _p(120, 54),
      4.5 / 240,
      Paint()..color = const Color(0xFFFFF7D6),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BorhanLogoPainter oldDelegate) =>
      oldDelegate.palette != palette ||
      oldDelegate.fallProgress != fallProgress ||
      oldDelegate.thud != thud ||
      oldDelegate.openProgress != openProgress ||
      oldDelegate.checkProgress != checkProgress ||
      oldDelegate.checkOffsetY != checkOffsetY ||
      oldDelegate.checkScale != checkScale ||
      oldDelegate.checkOpacity != checkOpacity ||
      oldDelegate.sparkleProgress != sparkleProgress ||
      oldDelegate.dustProgress != dustProgress ||
      oldDelegate.flipProgress != flipProgress ||
      oldDelegate.ringProgress != ringProgress;
}
