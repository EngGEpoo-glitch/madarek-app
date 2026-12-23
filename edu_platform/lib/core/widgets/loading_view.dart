import 'package:material_ui/material_ui.dart';

import '../theme/borhan_theme.dart';

/// حالة التحميل الموحّدة: Spinner ذهبي، نص بسيط، و3 كروت Skeleton
/// ارتفاعها 86 وانحناءها 20 عليها لمعة بتلف في 1.3 ثانية.
///
/// مع تقليل الحركة اللمعة بتقف والكروت بتفضل ثابتة.
class LoadingView extends StatefulWidget {
  const LoadingView({super.key, this.message = 'بنجهّز محاضراتك…'});

  final String message;

  @override
  State<LoadingView> createState() => _LoadingViewState();
}

class _LoadingViewState extends State<LoadingView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmer = AnimationController(
    vsync: this,
    duration: BorhanMotion.shimmer,
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!MediaQuery.disableAnimationsOf(context)) {
      _shimmer.repeat();
    }
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final BorhanTokens t = BorhanColors.of(context);
    return ListView(
      padding: const EdgeInsets.all(BorhanSpace.cardPadding),
      children: [
        const SizedBox(height: BorhanSpace.xxl),
        Center(child: CircularProgressIndicator(color: t.gold, strokeWidth: 3)),
        const SizedBox(height: BorhanSpace.md),
        Text(
          widget.message,
          textAlign: TextAlign.center,
          style: BorhanType.bodySmall.copyWith(color: t.muted),
        ),
        const SizedBox(height: BorhanSpace.xxl),
        for (int i = 0; i < 3; i++) ...[
          _SkeletonCard(animation: _shimmer),
          if (i < 2) const SizedBox(height: BorhanSpace.cardGap),
        ],
      ],
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final BorhanTokens t = BorhanColors.of(context);
    return Container(
      height: 86,
      padding: const EdgeInsets.all(BorhanSpace.cardPadding),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(BorhanRadius.card),
        border: Border.all(color: t.hairline),
      ),
      child: Row(
        children: [
          _SkeletonBlock(width: 46, height: 46, animation: animation),
          const SizedBox(width: BorhanSpace.md),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SkeletonBlock(width: 180, height: 14, animation: animation),
                const SizedBox(height: 9),
                _SkeletonBlock(width: 120, height: 12, animation: animation),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock({
    required this.width,
    required this.height,
    required this.animation,
  });

  final double width;
  final double height;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final BorhanTokens t = BorhanColors.of(context);
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        // اللمعة بتعدّي على الكتلة من الشمال لليمين؛ في تقليل الحركة
        // الكتلة لونها ثابت.
        final double shift = reduceMotion ? -1 : animation.value * 2 - 1;
        // في الدارك الـ inset أغمق من الكارت، فالكتلة بتاخد سطح أفتح
        // منه عشان تبان؛ في الفاتح العكس.
        final bool dark = t.brightness == Brightness.dark;
        final Color base = dark ? t.cardHigh : t.inset;
        final Color highlight = dark ? t.control : t.card;
        return Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(BorhanRadius.tile),
            gradient: LinearGradient(
              begin: Alignment(shift - 1, 0),
              end: Alignment(shift + 1, 0),
              colors: [base, highlight, base],
            ),
          ),
        );
      },
    );
  }
}
