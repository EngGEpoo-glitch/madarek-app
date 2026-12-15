import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../../../core/theme/borhan_theme.dart';

/// A YouTube lecture, played inside the app.
///
/// The player is YouTube's own embedded player: the video stays in the frame,
/// nothing is downloaded or re-published, and the branding stays where YouTube
/// puts it. Opening the YouTube app is never offered, which is what the student
/// used to get instead of the lecture.
class YoutubeLecturePlayer extends StatefulWidget {
  const YoutubeLecturePlayer({
    super.key,
    required this.videoId,
    this.onPosition,
  });

  final String videoId;

  /// Called as the video plays, with the position and the length in seconds.
  /// The screen uses it for the same progress record the file player writes.
  final void Function(int positionSeconds, int durationSeconds)? onPosition;

  @override
  State<YoutubeLecturePlayer> createState() => _YoutubeLecturePlayerState();
}

class _YoutubeLecturePlayerState extends State<YoutubeLecturePlayer> {
  late final YoutubePlayerController _controller;
  StreamSubscription<YoutubeVideoState>? _stateSubscription;

  @override
  void initState() {
    super.initState();
    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: false,
      params: const YoutubePlayerParams(
        showFullscreenButton: false,
        // The lecture stays in its frame on the page, which is what was asked
        // for: no hand-off to another surface.
        playsInline: true,
        strictRelatedVideos: true,
        showVideoAnnotations: false,
      ),
    );
    _stateSubscription = _controller.videoStateStream.listen((state) {
      final report = widget.onPosition;
      if (report == null) return;
      final seconds = state.position.inSeconds;
      if (seconds <= 0) return;
      // The length comes from the player's own metadata, the same way the file
      // player takes it from the controller.
      final duration = _controller.value.metaData.duration.inSeconds;
      report(seconds, duration);
    });
  }

  @override
  void dispose() {
    _stateSubscription?.cancel();
    _controller.close();
    super.dispose();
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
          child: YoutubePlayer(controller: _controller, aspectRatio: 16 / 9),
        ),
      ),
    );
  }
}
