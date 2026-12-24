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
/// The quality YouTube is actually playing, as the student reads it.
/// The embedded player reports names like `hd720`; anything unknown or
/// not yet reported reads as still being decided, never as a guess.
String youtubeQualityLabel(String? raw) => switch (raw) {
  'tiny' => '144p',
  'small' => '240p',
  'medium' => '360p',
  'large' => '480p',
  'hd720' => '720p',
  'hd1080' => '1080p',
  'hd1440' => '1440p',
  'hd2160' => '2160p',
  'highres' => 'أعلى جودة',
  _ => 'لسه بتتحدد',
};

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
    this.volume = 70,
    this.isMuted = false,
    this.playbackQuality,
    this.onVolumeChanged,
    this.onToggleMute,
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

  /// مستوى الصوت من 0 إلى 100، بيبدأ 70. الكتم بيخفي الصوت بس وبيفضل
  /// المستوى محفوظ زي ما هو لما الصوت يرجع.
  final int volume;
  final bool isMuted;

  /// الجودة الفعلية اللي يوتيوب مشغّلها دلوقتي (`hd720` مثلًا)، أو
  /// null لو لسه ما اتبلغتش. مفيش اختيار يدوي: المشغل المضمّن ما
  /// بيوفّرش لا قائمة الجودات المتاحة ولا تغيير الجودة، فالقائمة
  /// بتعرض «تلقائي» كمختارة والفعلية جنبها بصراحة.
  final String? playbackQuality;
  final ValueChanged<int>? onVolumeChanged;
  final VoidCallback? onToggleMute;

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
  bool _settingsOpen = false;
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
      if (mounted && widget.isPlaying && !_settingsOpen) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    if (_settingsOpen) {
      setState(() => _settingsOpen = false);
      _armHideTimer();
      return;
    }
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _armHideTimer();
  }

  void _toggleSettings() {
    setState(() {
      _settingsOpen = !_settingsOpen;
      if (_settingsOpen) _controlsVisible = true;
    });
    if (!_settingsOpen) _armHideTimer();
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
              // الترس و⋮ جوه إطار المشغل نفسه، فوق يمين (نهاية الاتجاه)،
              // وبيفتحوا نفس قائمة الجودة والصوت.
              PositionedDirectional(
                top: 10,
                end: 10,
                child: SafeArea(
                  bottom: false,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _OverlayIconButton(
                        key: const ValueKey('borhan-yt-gear'),
                        colors: colors,
                        icon: Icons.settings_rounded,
                        tooltip: 'الجودة والصوت',
                        onPressed: _toggleSettings,
                      ),
                      const SizedBox(width: 8),
                      _OverlayIconButton(
                        key: const ValueKey('borhan-yt-more'),
                        colors: colors,
                        icon: Icons.more_vert_rounded,
                        tooltip: 'الجودة والصوت',
                        onPressed: _toggleSettings,
                      ),
                    ],
                  ),
                ),
              ),
              if (_settingsOpen)
                PositionedDirectional(
                  top: 62,
                  end: 10,
                  child: _SettingsPanel(
                    colors: colors,
                    playbackQuality: widget.playbackQuality,
                    volume: widget.volume,
                    isMuted: widget.isMuted,
                    onVolumeChanged: widget.onVolumeChanged,
                    onToggleMute: widget.onToggleMute,
                  ),
                ),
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
                    volume: widget.volume,
                    isMuted: widget.isMuted,
                    onVolumeChanged: widget.onVolumeChanged,
                    onToggleMute: widget.onToggleMute,
                    onOpenSettings: _toggleSettings,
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

/// شريط المشغل نفسه: صف للتقدم والوقت، وصف للتشغيل والصوت والترس
/// وملء الشاشة — كله جوه إطار الفيديو، مش تحت الفيديو.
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
    required this.volume,
    required this.isMuted,
    required this.onVolumeChanged,
    required this.onToggleMute,
    required this.onOpenSettings,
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
  final int volume;
  final bool isMuted;
  final ValueChanged<int>? onVolumeChanged;
  final VoidCallback? onToggleMute;
  final VoidCallback onOpenSettings;

  Widget _barButton({
    required Key key,
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
    double size = 24,
  }) {
    return IconButton(
      key: key,
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.all(4),
      constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
      icon: Icon(icon, color: colors.ink, size: size),
      onPressed: onPressed,
    );
  }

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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(positionLabel, style: timeStyle),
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
                child: Text(durationLabel, style: timeStyle),
              ),
            ],
          ),
          Row(
            children: [
              _barButton(
                key: const ValueKey('borhan-yt-play-pause'),
                tooltip: isPlaying ? 'إيقاف' : 'تشغيل',
                icon: isPlaying
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                size: 26,
                onPressed: onPlayPause,
              ),
              _barButton(
                key: const ValueKey('borhan-yt-back-10'),
                tooltip: 'تأخير ١٠ ثوانٍ',
                icon: Icons.replay_10_rounded,
                onPressed: () => onSeekRelative(-10),
              ),
              _barButton(
                key: const ValueKey('borhan-yt-forward-10'),
                tooltip: 'تقديم ١٠ ثوانٍ',
                icon: Icons.forward_10_rounded,
                onPressed: () => onSeekRelative(10),
              ),
              _VolumeControls(
                colors: colors,
                volume: volume,
                isMuted: isMuted,
                onVolumeChanged: onVolumeChanged,
                onToggleMute: onToggleMute,
                compact: true,
              ),
              const Spacer(),
              _barButton(
                key: const ValueKey('borhan-yt-bar-gear'),
                tooltip: 'الجودة والصوت',
                icon: Icons.settings_rounded,
                onPressed: onOpenSettings,
              ),
              _barButton(
                key: const ValueKey('borhan-yt-fullscreen'),
                tooltip: isFullscreen ? 'تصغير' : 'ملء الشاشة',
                icon: isFullscreen
                    ? Icons.fullscreen_exit_rounded
                    : Icons.fullscreen_rounded,
                onPressed: onToggleFullscreen,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// الصوت في شريط المشغل: كتم بيحفظ المستوى، وسلايدر 0–100 بيطبق فورًا.
class _VolumeControls extends StatelessWidget {
  const _VolumeControls({
    required this.colors,
    required this.volume,
    required this.isMuted,
    required this.onVolumeChanged,
    required this.onToggleMute,
    this.compact = false,
  });

  final BorhanTokens colors;
  final int volume;
  final bool isMuted;
  final ValueChanged<int>? onVolumeChanged;
  final VoidCallback? onToggleMute;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final effective = isMuted ? 0 : volume;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: const ValueKey('borhan-yt-mute'),
          tooltip: isMuted ? 'تشغيل الصوت' : 'كتم الصوت',
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.all(4),
          constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
          icon: Icon(
            effective == 0
                ? Icons.volume_off_rounded
                : effective < 50
                ? Icons.volume_down_rounded
                : Icons.volume_up_rounded,
            color: colors.ink,
            size: 24,
          ),
          onPressed: onToggleMute,
        ),
        SizedBox(
          width: compact ? 72 : 104,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: colors.goldDeep,
              inactiveTrackColor: colors.controlBorder,
              thumbColor: colors.gold,
              overlayColor: colors.gold.withValues(alpha: 0.18),
              trackHeight: 3,
            ),
            child: Slider(
              key: const ValueKey('borhan-yt-volume'),
              value: effective.toDouble(),
              min: 0,
              max: 100,
              onChanged: onVolumeChanged == null
                  ? null
                  : (value) => onVolumeChanged!(value.round()),
            ),
          ),
        ),
        SizedBox(
          width: 30,
          child: Text(
            '$effective',
            style: BorhanType.caption.copyWith(color: colors.muted),
          ),
        ),
      ],
    );
  }
}

/// قائمة الترس/⋮: الجودة بصراحة — «تلقائي» هي المختارة، والفعلية
/// اللي يوتيوب مشغّلها معروضة جنبها. المشغل المضمّن (IFrame) ما
/// بيوفّرش اختيار جودة يدوي ولا قائمة بالجودات المتاحة للفيديو،
/// فمفيش اختيار شكلي ما بيطبقش؛ يوتيوب بيختار حسب سرعة النت
/// والمتاح للفيديو نفسه.
class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({
    required this.colors,
    required this.playbackQuality,
    required this.volume,
    required this.isMuted,
    required this.onVolumeChanged,
    required this.onToggleMute,
  });

  final BorhanTokens colors;
  final String? playbackQuality;
  final int volume;
  final bool isMuted;
  final ValueChanged<int>? onVolumeChanged;
  final VoidCallback? onToggleMute;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('borhan-yt-settings'),
      width: 272,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.card.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(BorhanRadius.tile),
        border: Border.all(color: colors.hairline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'الجودة',
            style: BorhanType.caption.copyWith(
              color: colors.muted,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.check_rounded, size: 18, color: colors.goldDeep),
              const SizedBox(width: 6),
              const Expanded(child: Text('تلقائي (المختارة)')),
              Text(
                'الفعلي: ${youtubeQualityLabel(playbackQuality)}',
                key: const ValueKey('borhan-yt-quality-actual'),
                style: BorhanType.caption.copyWith(color: colors.muted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'يوتيوب بيختارها حسب سرعة النت والمتاح للفيديو. '
            'المشغل المضمّن ما بيوفّرش اختيار يدوي.',
            style: BorhanType.caption.copyWith(color: colors.muted),
          ),
          const SizedBox(height: 10),
          Text(
            'الصوت',
            style: BorhanType.caption.copyWith(
              color: colors.muted,
              fontWeight: FontWeight.w800,
            ),
          ),
          _VolumeControls(
            colors: colors,
            volume: volume,
            isMuted: isMuted,
            onVolumeChanged: onVolumeChanged,
            onToggleMute: onToggleMute,
          ),
        ],
      ),
    );
  }
}
