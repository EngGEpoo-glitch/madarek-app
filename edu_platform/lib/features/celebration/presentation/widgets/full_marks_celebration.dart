import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/borhan_theme.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/models/xp_award.dart';
import '../../domain/full_marks.dart';

/// Shows the full-marks celebration over the current screen.
///
/// The dialog cannot be dismissed by tapping outside it: the moment is the
/// point, and a stray tap on the way out would swallow it.
Future<void> showFullMarksCelebration(
  BuildContext context,
  FullMarksAward award,
) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'العلامة الكاملة',
    barrierColor: AppTheme.ink.withValues(alpha: 0.74),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (context, animation, secondaryAnimation) =>
        FullMarksCelebration(award: award),
  );
}

/// Confetti and a title for a student who answered everything correctly.
///
/// When the device asks for reduced motion the confetti is skipped and the
/// title is shown calmly, still and at full size, rather than the moment being
/// lost.
class FullMarksCelebration extends StatefulWidget {
  const FullMarksCelebration({super.key, required this.award});

  final FullMarksAward award;

  /// How long the confetti falls before the screen settles.
  static const animationDuration = Duration(milliseconds: 2800);

  @override
  State<FullMarksCelebration> createState() => _FullMarksCelebrationState();
}

class _FullMarksCelebrationState extends State<FullMarksCelebration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: FullMarksCelebration.animationDuration,
  );
  late final List<_ConfettiPiece> _pieces = _ConfettiPiece.scatter();
  late final Animation<double> _entrance = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.18, curve: Curves.easeOutCubic),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Read after the first dependencies so a device setting, or a test, that
    // turns motion off is honoured before anything moves.
    if (!prefersReducedMotion(context)) _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final card = _CelebrationCard(
      award: widget.award,
      onDone: () => Navigator.of(context).maybePop(),
    );

    if (prefersReducedMotion(context)) {
      // Still, not smaller: the same card at the same size, with nothing
      // moving behind it.
      return Material(
        type: MaterialType.transparency,
        child: Center(child: card),
      );
    }

    // The celebration is drawn over whatever the student was looking at, so it
    // carries its own Material: without one the text would fall back to the
    // system font instead of the app's Arabic face.
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) => CustomPaint(
                  key: const Key('full-marks-confetti'),
                  painter: _ConfettiPainter(
                    progress: _controller.value,
                    pieces: _pieces,
                  ),
                ),
              ),
            ),
          ),
          Center(
            child: FadeTransition(
              opacity: _entrance,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.92, end: 1).animate(_entrance),
                child: card,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// True when the platform asks for less motion, so the celebration can drop the
/// confetti instead of playing it anyway.
bool prefersReducedMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

class _CelebrationCard extends StatelessWidget {
  const _CelebrationCard({required this.award, required this.onDone});

  final FullMarksAward award;
  final VoidCallback onDone;

  static const _deepGold = Color(0xFFB4761B);

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('full-marks-card'),
      margin: const EdgeInsets.symmetric(horizontal: 26),
      padding: const EdgeInsets.fromLTRB(24, 26, 24, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 34,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _Medal(),
          const SizedBox(height: 18),
          const Text(
            'إنجاز جديد',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 2.4,
              color: _deepGold,
            ),
          ),
          const SizedBox(height: 6),
          // The gradient sits inside the glyphs, so the title reads as one
          // engraved line rather than a coloured label.
          ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFF0B849), _deepGold],
            ).createShader(bounds),
            child: const Text(
              'العلامة الكاملة',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w900,
                height: 1.25,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'أجبت على كل الأسئلة إجابة كاملة.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: BorhanColors.of(context).muted),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF6E3),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF3DDB0)),
            ),
            child: Text(
              award.markLabel,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: _deepGold,
              ),
            ),
          ),
          if (award.points != null) ...[
            const SizedBox(height: 10),
            Text(
              'وربحت ${xpPointsLabel(award.points!)}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: BorhanColors.of(context).muted),
            ),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton(
              key: const Key('full-marks-done'),
              onPressed: onDone,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'كمّل',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The medal itself: a gold disc with an inner ring and a medal glyph.
class _Medal extends StatelessWidget {
  const _Medal();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 76,
      height: 76,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF7C765), Color(0xFFE3A62C), Color(0xFFB4761B)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFE3A62C).withValues(alpha: 0.45),
            blurRadius: 22,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Container(
        margin: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.65)),
        ),
        child: const Icon(
          Icons.workspace_premium_rounded,
          color: Colors.white,
          size: 38,
        ),
      ),
    );
  }
}

/// One piece of confetti: where it starts, how it drifts, and how it spins.
class _ConfettiPiece {
  const _ConfettiPiece({
    required this.start,
    required this.drift,
    required this.delay,
    required this.speed,
    required this.spin,
    required this.color,
    required this.size,
    required this.round,
  });

  final double start;
  final double drift;
  final double delay;
  final double speed;
  final double spin;
  final Color color;
  final double size;
  final bool round;

  /// A fixed scatter, so the celebration looks the same every time it is earned
  /// and a screenshot of it means something.
  static List<_ConfettiPiece> scatter() {
    final random = math.Random(7);
    const colors = [
      AppTheme.primary,
      AppTheme.accent,
      Color(0xFF3FC1A0),
      Color(0xFFE8637A),
      Color(0xFF7E8BFF),
      Color(0xFFE3A62C),
    ];
    return List.generate(150, (index) {
      return _ConfettiPiece(
        start: random.nextDouble(),
        drift: (random.nextDouble() - 0.5) * 0.36,
        delay: random.nextDouble() * 0.32,
        speed: 0.85 + random.nextDouble() * 0.55,
        spin: (random.nextDouble() - 0.5) * 14,
        color: colors[index % colors.length],
        size: 5 + random.nextDouble() * 7,
        round: index % 3 == 0,
      );
    });
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({required this.progress, required this.pieces});

  final double progress;
  final List<_ConfettiPiece> pieces;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final piece in pieces) {
      final local = ((progress - piece.delay) / piece.speed).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final y = -0.08 + local * 1.18;
      if (y > 1.05) continue;
      final x = piece.start + piece.drift * local;
      // Pieces fade over the last fifth of their fall so nothing snaps away.
      final fade = local > 0.8 ? (1 - (local - 0.8) / 0.2) : 1.0;
      paint.color = piece.color.withValues(alpha: fade.clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(x * size.width, y * size.height);
      canvas.rotate(piece.spin * local * math.pi);
      if (piece.round) {
        canvas.drawCircle(Offset.zero, piece.size / 2.2, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: piece.size,
              height: piece.size * 0.55,
            ),
            const Radius.circular(2),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
