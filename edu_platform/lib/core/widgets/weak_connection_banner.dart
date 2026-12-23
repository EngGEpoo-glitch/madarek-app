import 'package:material_ui/material_ui.dart';

import '../theme/borhan_theme.dart';

/// شريط ضعف النت: بيظهر فوق الشاشة والمحتوى لسه موجود، بنقطة تحذير
/// نابضة ونص بسيط. اللي بيقرر إمتى يظهر هو الشاشة/مصدر حالة النت؛
/// الويدجت نفسها شكل بس، وبتختفي بنعومة لما `visible` تبقى false.
///
/// مع تقليل الحركة النقطة ثابتة والظهور فوري.
class WeakConnectionBanner extends StatefulWidget {
  const WeakConnectionBanner({
    super.key,
    this.visible = true,
    this.message = 'النت ضعيف شوية، استنى لحظة…',
  });

  final bool visible;
  final String message;

  @override
  State<WeakConnectionBanner> createState() => _WeakConnectionBannerState();
}

class _WeakConnectionBannerState extends State<WeakConnectionBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _syncPulse();
  }

  @override
  void didUpdateWidget(WeakConnectionBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  void _syncPulse() {
    // النبضة تشتغل بس والشريط ظاهر، عشان ما تفضلش حركة شغالة
    // على طول ورا الشاشة.
    if (widget.visible && !MediaQuery.disableAnimationsOf(context)) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final BorhanTokens t = BorhanColors.of(context);
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);

    final Widget banner = Semantics(
      liveRegion: true,
      label: widget.message,
      child: Container(
        width: double.infinity,
        color: t.warning.withValues(alpha: 0.14),
        padding: const EdgeInsets.symmetric(
          horizontal: BorhanSpace.cardPadding,
          vertical: 10,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedBuilder(
              animation: _pulse,
              builder: (context, child) {
                final double opacity = reduceMotion
                    ? 1
                    : 0.35 + 0.65 * Curves.easeInOut.transform(_pulse.value);
                return Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: t.warning.withValues(alpha: opacity),
                  ),
                );
              },
            ),
            const SizedBox(width: BorhanSpace.sm),
            Flexible(
              child: Text(
                widget.message,
                style: BorhanType.bodySmall.copyWith(
                  color: t.warning,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (reduceMotion) {
      return widget.visible ? banner : const SizedBox.shrink();
    }
    return AnimatedSize(
      duration: BorhanMotion.entry,
      curve: BorhanMotion.entryCurve,
      alignment: Alignment.topCenter,
      child: widget.visible ? banner : const SizedBox(width: double.infinity),
    );
  }
}
