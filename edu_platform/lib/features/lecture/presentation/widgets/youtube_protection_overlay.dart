import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/borhan_theme.dart';

/// طبقة برهان فوق مشغل يوتيوب المضمّن.
///
/// الطبقة دي هي اللي بتستقبل كل لمسة فوق الفيديو: مفيش ضغطة بتوصل
/// ليوتيوب نفسه، فمفيش ضغطة مطوّلة تفتح قائمة، ولا زرار يفتح تطبيق
/// يوتيوب، ولا لينك يتنسخ. التحكم كله بأزرار برهان: تشغيل/إيقاف،
/// تقديم وتأخير ١٠ ثوانٍ، شريط تقدّم، وتكبير ملء شاشة من عندنا.
///
/// العلامة المائية بكود الطالب بس — الاسم ما بيظهرش هنا أبدًا — وبتتحرك
/// بين أماكن مختلفة فوق الفيديو عشان أي تصوير للشاشة يبان صاحبه،
/// وبتفضل ظاهرة في ملء الشاشة لأن الطبقة نفسها بتفضل فوق المشغل.
///
/// حدودها بصراحة: الطبقة ما تمنعش تصوير الشاشة بموبايل تاني، ولا تمنع
/// لينك يوتيوب لو اتسرّب من برّه التطبيق. هي بتقفل باب اللمس جوه
/// التطبيق وبتخلّي أي نسخة متصوّرة متعلّمة بكود صاحبها، وبس.
class BorhanYoutubeOverlay extends StatefulWidget {
  const BorhanYoutubeOverlay({
    super.key,
    required this.watermarkText,
    required this.isPlaying,
    required this.position,
    required this.duration,
    required this.isFullscreen,
    required this.onPlayPause,
    required this.onSeekRelative,
    required this.onSeekFraction,
    required this.onToggleFullscreen,
  });

  /// كود الطالب، أو البديل الآمن «برهان» لو الكود مش متاح.
  final String watermarkText;
  final bool isPlaying;
  final Duration position;
  final Duration duration;
  final bool isFullscreen;
  final VoidCallback onPlayPause;

  /// تقديم/تأخير نسبي بالثواني (موجب تقديم، سالب تأخير).
  final ValueChanged<int> onSeekRelative;

  /// قفزة لموضع في الفيديو كنسبة من 0 إلى 1.
  final ValueChanged<double> onSeekFraction;
  final VoidCallback onToggleFullscreen;

  /// أماكن العلامة المائية بالترتيب، جوّه مستطيل الفيديو نفسه.
  static const List<Alignment> watermarkStops = [
    Alignment(-0.82, -0.78),
    Alignment(0.82, -0.62),
    Alignment(-0.7, 0.05),
    Alignment(0.72, 0.32),
    Alignment(0, -0.82),
    Alignment(-0.82, 0.42),
  ];

  /// كل قد إيه العلامة تتنقل لمكان جديد.
  static const Duration watermarkStep = Duration(seconds: 7);

  @override
  State<BorhanYoutubeOverlay> createState() => _BorhanYoutubeOverlayState();
}

class _BorhanYoutubeOverlayState extends State<BorhanYoutubeOverlay> {
  bool _controlsVisible = true;
  int _watermarkIndex = 0;
  double? _dragFraction;
  Timer? _hideTimer;
  Timer? _watermarkTimer;

  @override
  void initState() {
    super.initState();
    _watermarkTimer = Timer.periodic(BorhanYoutubeOverlay.watermarkStep, (_) {
      if (!mounted) return;
      setState(
        () => _watermarkIndex =
            (_watermarkIndex + 1) % BorhanYoutubeOverlay.watermarkStops.length,
      );
    });
    _armHideTimer();
  }

  @override
  void didUpdateWidget(BorhanYoutubeOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !oldWidget.isPlaying) {
      _armHideTimer();
    } else if (!widget.isPlaying && oldWidget.isPlaying) {
      _hideTimer?.cancel();
      _controlsVisible = true;
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _watermarkTimer?.cancel();
    super.dispose();
  }

  void _armHideTimer() {
    _hideTimer?.cancel();
    if (!widget.isPlaying) return;
    _hideTimer = Timer(const Duration(milliseconds: 3500), () {
      if (mounted && widget.isPlaying) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _armHideTimer();
  }

  void _interacted() {
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    _armHideTimer();
  }

  double get _fraction {
    final total = widget.duration.inMilliseconds;
    if (total <= 0) return 0;
    return (widget.position.inMilliseconds / total).clamp(0.0, 1.0);
  }

  static String _clock(Duration value) {
    final total = math.max(0, value.inSeconds);
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = total % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // مستطيل الفيديو الحقيقي (16:9) جوّه المساحة المتاحة: في ملء
        // الشاشة الطبقة بتغطي الشاشة كلها والفيديو في النص بين شريطين
        // سود، والعلامة لازم تفضل فوق الفيديو نفسه مش فوق الشريط.
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final videoWidth = math.min(width, height * 16 / 9);
        final videoHeight = videoWidth * 9 / 16;
        final videoLeft = (width - videoWidth) / 2;
        final videoTop = (height - videoHeight) / 2;

        return Stack(
          fit: StackFit.expand,
          children: [
            // درع اللمس: بيبتلع كل ضغطة فوق الفيديو — بما فيها الضغطة
            // المطوّلة — فمفيش حاجة بتوصل ليوتيوب. الضغطة العادية
            // بتظهر/تخفي أزرار برهان بس.
            Positioned.fill(
              child: GestureDetector(
                key: const ValueKey('borhan-yt-shield'),
                behavior: HitTestBehavior.opaque,
                onTap: _toggleControls,
                onLongPress: () {},
              ),
            ),
            // العلامة المائية: فوق الفيديو، متحركة، وما بتستقبلش لمس.
            Positioned(
              left: videoLeft,
              top: videoTop,
              width: videoWidth,
              height: videoHeight,
              child: IgnorePointer(
                child: AnimatedAlign(
                  duration: const Duration(milliseconds: 1200),
                  curve: Curves.easeInOut,
                  alignment:
                      BorhanYoutubeOverlay.watermarkStops[_watermarkIndex],
                  child: _Watermark(text: widget.watermarkText),
                ),
              ),
            ),
            if (!widget.isPlaying)
              Center(
                child: _CenterPlayButton(
                  colors: colors,
                  onPressed: () {
                    _interacted();
                    widget.onPlayPause();
                  },
                ),
              ),
            if (_controlsVisible) ...[
              if (widget.isFullscreen)
                PositionedDirectional(
                  top: 10,
                  start: 10,
                  child: SafeArea(
                    child: _OverlayIconButton(
                      key: const ValueKey('borhan-yt-back'),
                      colors: colors,
                      icon: Icons.arrow_back_rounded,
                      tooltip: 'رجوع من ملء الشاشة',
                      onPressed: widget.onToggleFullscreen,
                    ),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  child: _ControlsBar(
                    colors: colors,
                    isPlaying: widget.isPlaying,
                    isFullscreen: widget.isFullscreen,
                    positionLabel: _clock(widget.position),
                    durationLabel: _clock(widget.duration),
                    fraction: _dragFraction ?? _fraction,
                    seekEnabled: widget.duration > Duration.zero,
                    onPlayPause: () {
                      _interacted();
                      widget.onPlayPause();
                    },
                    onSeekRelative: (seconds) {
                      _interacted();
                      widget.onSeekRelative(seconds);
                    },
                    onSeekChanged: (value) =>
                        setState(() => _dragFraction = value),
                    onSeekEnd: (value) {
                      setState(() => _dragFraction = null);
                      _interacted();
                      widget.onSeekFraction(value);
                    },
                    onToggleFullscreen: widget.onToggleFullscreen,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// العلامة المائية نفسها: كود الطالب بس، بوضوح متوسط يبان في أي
/// تصوير من غير ما يغطي على الشرح.
class _Watermark extends StatelessWidget {
  const _Watermark({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('borhan-yt-watermark'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(BorhanRadius.pill),
      ),
      child: Text(
        text,
        textDirection: TextDirection.ltr,
        style: TextStyle(
          fontFamily: BorhanType.family,
          fontSize: 13,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.2,
          color: Colors.white.withValues(alpha: 0.78),
          shadows: const [Shadow(color: Color(0x8C000000), blurRadius: 6)],
        ),
      ),
    );
  }
}

class _CenterPlayButton extends StatelessWidget {
  const _CenterPlayButton({required this.colors, required this.onPressed});

  final BorhanTokens colors;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: colors.gold,
      shape: const CircleBorder(),
      elevation: 4,
      shadowColor: Colors.black.withValues(alpha: 0.35),
      child: InkWell(
        key: const ValueKey('borhan-yt-center-play'),
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox(
          width: 64,
          height: 64,
          child: Icon(
            Icons.play_arrow_rounded,
            size: 38,
            color: colors.goldInk,
            semanticLabel: 'تشغيل',
          ),
        ),
      ),
    );
  }
}

class _OverlayIconButton extends StatelessWidget {
  const _OverlayIconButton({
    super.key,
    required this.colors,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final BorhanTokens colors;
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: colors.card.withValues(alpha: 0.94),
      shape: CircleBorder(side: BorderSide(color: colors.hairline)),
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon, color: colors.ink, size: 22),
        onPressed: onPressed,
      ),
    );
  }
}

class _ControlsBar extends StatelessWidget {
  const _ControlsBar({
    required this.colors,
    required this.isPlaying,
    required this.isFullscreen,
    required this.positionLabel,
    required this.durationLabel,
    required this.fraction,
    required this.seekEnabled,
    required this.onPlayPause,
    required this.onSeekRelative,
    required this.onSeekChanged,
    required this.onSeekEnd,
    required this.onToggleFullscreen,
  });

  final BorhanTokens colors;
  final bool isPlaying;
  final bool isFullscreen;
  final String positionLabel;
  final String durationLabel;
  final double fraction;
  final bool seekEnabled;
  final VoidCallback onPlayPause;
  final ValueChanged<int> onSeekRelative;
  final ValueChanged<double> onSeekChanged;
  final ValueChanged<double> onSeekEnd;
  final VoidCallback onToggleFullscreen;

  @override
  Widget build(BuildContext context) {
    final timeStyle = BorhanType.caption.copyWith(color: colors.muted);
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colors.card.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(BorhanRadius.tile),
        border: Border.all(color: colors.hairline),
      ),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('borhan-yt-play-pause'),
            tooltip: isPlaying ? 'إيقاف' : 'تشغيل',
            icon: Icon(
              isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: colors.ink,
              size: 26,
            ),
            onPressed: onPlayPause,
          ),
          IconButton(
            key: const ValueKey('borhan-yt-back-10'),
            tooltip: 'تأخير ١٠ ثوانٍ',
            icon: Icon(Icons.replay_10_rounded, color: colors.ink, size: 24),
            onPressed: () => onSeekRelative(-10),
          ),
          IconButton(
            key: const ValueKey('borhan-yt-forward-10'),
            tooltip: 'تقديم ١٠ ثوانٍ',
            icon: Icon(Icons.forward_10_rounded, color: colors.ink, size: 24),
            onPressed: () => onSeekRelative(10),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: colors.goldDeep,
                inactiveTrackColor: colors.controlBorder,
                thumbColor: colors.gold,
                overlayColor: colors.gold.withValues(alpha: 0.18),
                trackHeight: 3,
              ),
              child: Slider(
                key: const ValueKey('borhan-yt-progress'),
                value: fraction.clamp(0.0, 1.0),
                onChanged: seekEnabled ? onSeekChanged : null,
                onChangeEnd: seekEnabled ? onSeekEnd : null,
              ),
            ),
          ),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text('$positionLabel / $durationLabel', style: timeStyle),
          ),
          IconButton(
            key: const ValueKey('borhan-yt-fullscreen'),
            tooltip: isFullscreen ? 'تصغير' : 'ملء الشاشة',
            icon: Icon(
              isFullscreen
                  ? Icons.fullscreen_exit_rounded
                  : Icons.fullscreen_rounded,
              color: colors.ink,
              size: 24,
            ),
            onPressed: onToggleFullscreen,
          ),
        ],
      ),
    );
  }
}
