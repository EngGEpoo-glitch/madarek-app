import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../../../core/theme/borhan_theme.dart';
import 'youtube_protection_overlay.dart';

/// A YouTube lecture, played inside the app behind Borhan's own layer.
///
/// The video stays in YouTube's embedded player — nothing is downloaded or
/// re-published — but the student never touches that player: its controls
/// are off, its pointer events are off, and [BorhanYoutubeOverlay] sits on
/// top of it (including in fullscreen) taking every tap. Play/pause,
/// ±10 seconds, the progress bar and the fullscreen button are Borhan's,
/// and a moving watermark carries the student's code — never their name —
/// so a filmed copy names its owner.
///
/// Honest limits: this cannot stop someone filming the screen with another
/// phone, and it cannot protect a YouTube link that leaks outside the app.
/// It closes the touch path inside the app and marks what is filmed.
class YoutubeLecturePlayer extends StatefulWidget {
  const YoutubeLecturePlayer({
    super.key,
    required this.videoId,
    this.studentCode,
    this.onPosition,
    this.initialPositionSeconds = 0,
    this.initialDurationSeconds = 0,
  });

  final String videoId;

  /// The signed-in student's activation code, for the watermark. Null when
  /// it is not available (a teacher previewing, a legacy account): the
  /// watermark then shows [fallbackWatermark] instead of anything personal.
  final String? studentCode;

  /// Shown when no student code is available. A brand word, never a name.
  static const String fallbackWatermark = 'برهان';

  /// Called as the video plays, with the position, the length in seconds
  /// and whether it is playing. The screen uses it for the same progress
  /// record the file player writes; the playing flag is what separates a
  /// played stretch from a seek.
  final void Function(int positionSeconds, int durationSeconds, bool isPlaying)?
  onPosition;

  /// Where playback starts: the student's saved resume point, so
  /// re-entering starts exactly where they stopped, never at zero.
  final int initialPositionSeconds;

  /// The saved length, so the overlay's time and bar are right from the
  /// first frame instead of waiting for the player's metadata.
  final int initialDurationSeconds;

  @override
  State<YoutubeLecturePlayer> createState() => _YoutubeLecturePlayerState();
}

class _YoutubeLecturePlayerState extends State<YoutubeLecturePlayer> {
  late final YoutubePlayerController _controller;
  StreamSubscription<YoutubeVideoState>? _stateSubscription;
  StreamSubscription<YoutubePlayerValue>? _valueSubscription;

  late Duration _position;
  late Duration _duration;
  bool _isPlaying = false;
  bool _isFullscreen = false;

  /// Volume 0–100, starting at 70. Muting keeps the level; unmuting
  /// restores it. Both apply to the player immediately.
  int _volume = 70;
  bool _isMuted = false;
  bool _volumeApplied = false;

  /// The quality YouTube is actually playing (`hd720`...), reported by
  /// the player. The embedded player offers no way to list the available
  /// qualities or to set one, so this is shown honestly next to the
  /// selected «تلقائي» and nothing pretends to be a manual choice.
  String? _playbackQuality;

  /// Whether this player currently owns the screen chrome (landscape lock +
  /// hidden system bars), so leaving the page always hands it back.
  bool _chromeApplied = false;

  String get _watermark {
    final code = widget.studentCode?.trim() ?? '';
    return code.isEmpty ? YoutubeLecturePlayer.fallbackWatermark : code;
  }

  @override
  void initState() {
    super.initState();
    _position = Duration(seconds: widget.initialPositionSeconds);
    _duration = Duration(seconds: widget.initialDurationSeconds);
    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: false,
      startSeconds: widget.initialPositionSeconds > 0
          ? widget.initialPositionSeconds.toDouble()
          : null,
      params: const YoutubePlayerParams(
        // Borhan's overlay is the only control surface: YouTube's own
        // controls and fullscreen button stay off, and the frame takes no
        // pointer events at all, so a long press cannot raise its menu and
        // no tap can open YouTube or copy the link.
        showControls: false,
        showFullscreenButton: false,
        pointerEvents: PointerEvents.none,
        enableKeyboard: false,
        playsInline: true,
        strictRelatedVideos: true,
        showVideoAnnotations: false,
      ),
    );
    _stateSubscription = _controller.videoStateStream.listen((state) {
      if (mounted && state.position != _position) {
        setState(() => _position = state.position);
      }
      final report = widget.onPosition;
      if (report == null) return;
      final seconds = state.position.inSeconds;
      // The length comes from the player's own metadata, the same way the
      // file player takes it from the controller.
      final duration = _controller.value.metaData.duration.inSeconds;
      report(seconds, duration, _isPlaying);
    });
    _valueSubscription = _controller.listen((value) {
      final playing =
          value.playerState == PlayerState.playing ||
          value.playerState == PlayerState.buffering;
      final duration = value.metaData.duration;
      final fullscreen = value.fullScreenOption.enabled;
      final quality = value.playbackQuality;
      if (mounted &&
          (playing != _isPlaying ||
              duration != _duration ||
              fullscreen != _isFullscreen ||
              quality != _playbackQuality)) {
        setState(() {
          _isPlaying = playing;
          if (duration > Duration.zero) _duration = duration;
          _isFullscreen = fullscreen;
          if (quality != null) _playbackQuality = quality;
        });
      }
      // The starting volume lands as soon as the player exists to hear it.
      if (!_volumeApplied && duration > Duration.zero) {
        _volumeApplied = true;
        _controller.setVolume(_volume);
      }
      // The package's own back handling can leave fullscreen without our
      // button; the chrome must follow whichever way it happened.
      if (fullscreen != _chromeApplied) _applyChrome(fullscreen);
    });
  }

  @override
  void dispose() {
    _stateSubscription?.cancel();
    _valueSubscription?.cancel();
    if (_chromeApplied) _applyChrome(false);
    _controller.close();
    super.dispose();
  }

  /// ملء الشاشة من عندنا: تدوير أفقي وإخفاء عناصر النظام، والرجوع
  /// بيرجّع كل حاجة زي ما كانت قبل ما الطالب يدوس تكبير.
  void _applyChrome(bool fullscreen) {
    _chromeApplied = fullscreen;
    if (fullscreen) {
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  void _togglePlayPause() {
    if (_isPlaying) {
      _controller.pauseVideo();
    } else {
      _controller.playVideo();
    }
  }

  void _seekRelative(int seconds) {
    var target = _position + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (_duration > Duration.zero && target > _duration) target = _duration;
    _controller.seekTo(seconds: target.inMilliseconds / 1000);
    setState(() => _position = target);
  }

  void _seekFraction(double fraction) {
    if (_duration <= Duration.zero) return;
    final target = Duration(
      milliseconds: (_duration.inMilliseconds * fraction).round(),
    );
    _controller.seekTo(seconds: target.inMilliseconds / 1000);
    setState(() => _position = target);
  }

  void _setVolume(int volume) {
    setState(() {
      _volume = volume.clamp(0, 100);
      if (_volume > 0) _isMuted = false;
    });
    if (_isMuted) _controller.mute();
    _controller.setVolume(_volume);
    if (!_isMuted) _controller.unMute();
  }

  void _toggleMute() {
    setState(() => _isMuted = !_isMuted);
    if (_isMuted) {
      _controller.mute();
    } else {
      _controller.unMute();
      _controller.setVolume(_volume);
    }
  }

  void _toggleFullscreen() {
    final next = !_isFullscreen;
    // Chrome first, so the rotation and the player's own fullscreen layer
    // arrive together instead of the page flashing portrait fullscreen.
    _applyChrome(next);
    if (next) {
      _controller.enterFullScreen();
    } else {
      _controller.exitFullScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(BorhanRadius.tile),
      child: ColoredBox(
        color: colors.inset,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: YoutubePlayer(
            controller: _controller,
            aspectRatio: 16 / 9,
            // Fullscreen is the student's explicit tap on Borhan's button,
            // never a side effect of rotating or dragging the player.
            autoFullScreen: false,
            enableFullScreenOnVerticalDrag: false,
            // The overlay renders inside the player's own overlay layer, so
            // it — watermark included — stays on top in fullscreen too.
            controlsBuilder: (context, isFullscreen) => BorhanYoutubeOverlay(
              watermarkText: _watermark,
              isPlaying: _isPlaying,
              position: _position,
              duration: _duration,
              isFullscreen: isFullscreen,
              onPlayPause: _togglePlayPause,
              onSeekRelative: _seekRelative,
              onSeekFraction: _seekFraction,
              onToggleFullscreen: _toggleFullscreen,
              volume: _volume,
              isMuted: _isMuted,
              playbackQuality: _playbackQuality,
              onVolumeChanged: _setVolume,
              onToggleMute: _toggleMute,
            ),
          ),
        ),
      ),
    );
  }
}
