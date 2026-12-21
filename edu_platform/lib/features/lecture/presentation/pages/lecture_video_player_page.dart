import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/app_message.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:chewie/chewie.dart';
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/error/failures.dart';
import '../../domain/youtube_link.dart';
import '../widgets/youtube_lecture_player.dart';
import '../../../../core/providers/lecture_content_provider.dart';
import '../../../../shared/models/lecture_progress.dart';
import '../../../../shared/models/xp_award.dart';
import '../../../student/presentation/providers/xp_providers.dart';
import '../../../attendance/domain/attendance.dart';
import '../../../attendance/presentation/attendance_form_dialog.dart';
import '../../../exam/presentation/widgets/secure_screen_scope.dart';
import '../../../student/presentation/providers/student_providers.dart';

class VideoPlayerRouteArgs {
  const VideoPlayerRouteArgs({
    required this.lectureId,
    required this.videoUrl,
    required this.trackProgress,
  });

  final String lectureId;
  final String videoUrl;
  final bool trackProgress;
}

class LectureVideoPlayerPage extends ConsumerStatefulWidget {
  const LectureVideoPlayerPage({super.key, required this.arguments});

  final VideoPlayerRouteArgs arguments;

  @override
  ConsumerState<LectureVideoPlayerPage> createState() =>
      _LectureVideoPlayerPageState();
}

class _LectureVideoPlayerPageState
    extends ConsumerState<LectureVideoPlayerPage> {
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  String? _error;
  int _lastUiSecond = -1;
  bool _isSavingProgress = false;
  bool _isAskingTeacher = false;
  bool _progressSaved = false;
  bool _finalProgressSaved = false;
  bool _progressSaveAttempted = false;

  /// A progress document that starts at "just begun" is what lets the rules
  /// bound every later write with the clock: without it the first write of a
  /// lecture would arrive already finished and nothing could measure it.
  bool _baselineSaved = false;
  bool _baselineInFlight = false;
  DateTime? _lastBaselineAttemptAt;
  DateTime? _lastProgressAttemptAt;
  int _lastPositionSeconds = 0;
  int _lastDurationSeconds = 0;

  /// Watch progress for the bar and percent label only. A notifier, so the
  /// per-second tick rebuilds those two widgets instead of the whole page
  /// (player, buttons and all) on a weak phone.
  final ValueNotifier<double> _progress = ValueNotifier(0);

  /// Set when the link cannot be played inside the app. YouTube, Drive and
  /// other page links answer with HTML, not a video stream, so the player
  /// cannot open them; the screen offers the link instead of a dead player.
  bool _linkOnly = false;
  String? _linkNote;
  bool _savingManualCompletion = false;

  /// The id of a YouTube lecture, which is played in the embedded player
  /// instead of being handed to the YouTube app.
  String? _youtubeId;

  /// Hosts whose links are pages, never a media file the in-app player can
  /// stream. A teacher pasting a YouTube or Drive link is the common case.
  static bool _isPageLink(String url) {
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    if (host.isEmpty) return false;
    const pageHosts = [
      'youtube.com',
      'youtu.be',
      'm.youtube.com',
      'music.youtube.com',
      'drive.google.com',
      'drive.usercontent.google.com',
      'vimeo.com',
      'facebook.com',
      'fb.watch',
    ];
    return pageHosts.any((page) => host == page || host.endsWith('.$page'));
  }

  @override
  void initState() {
    super.initState();
    final uri = Uri.tryParse(widget.arguments.videoUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      _error = 'رابط الفيديو غير صالح.';
      return;
    }

    // A YouTube lecture plays inside the app. Only links that are a web page
    // with no video of their own (Drive, Vimeo, Facebook) fall through to the
    // notice that offers to open them.
    final youtubeId = youtubeVideoId(widget.arguments.videoUrl);
    if (youtubeId != null) {
      _youtubeId = youtubeId;
      return;
    }

    if (_isPageLink(widget.arguments.videoUrl)) {
      _linkOnly = true;
      _linkNote = uri.host.contains('youtu')
          ? 'الرابط على يوتيوب، فيفتح خارج التطبيق.'
          : 'هذا الرابط يفتح خارج التطبيق.';
      return;
    }

    _videoController = VideoPlayerController.networkUrl(uri);
    _initializePlayer();
  }

  Future<void> _initializePlayer() async {
    try {
      final controller = _videoController!;
      await controller.initialize();
      controller.addListener(_onVideoChanged);
      _chewieController = ChewieController(
        videoPlayerController: controller,
        autoPlay: true,
        allowFullScreen: true,
        allowMuting: true,
        allowPlaybackSpeedChanging: false,
        aspectRatio: controller.value.aspectRatio,
        errorBuilder: (context, message) => Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'تعذر تشغيل الفيديو: $message',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ),
      );
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        setState(() {
          // A link the player cannot stream still works for the student: the
          // page offers to open it instead of leaving a dead player behind.
          _linkOnly = true;
          _linkNote = 'تعذر تشغيل هذا الرابط داخل التطبيق.';
        });
      }
    }
  }

  /// The embedded player reports where it is; the same record the file player
  /// writes is written from here, so a YouTube lecture counts like any other.
  void _onEmbeddedPosition(int second, int durationSeconds) {
    if (durationSeconds <= 0) return;
    final progress = (second / durationSeconds).clamp(0.0, 1.0);
    if (second != _lastUiSecond && mounted) {
      _lastUiSecond = second;
      _progress.value = progress;
    }
    _lastPositionSeconds = second;
    _lastDurationSeconds = durationSeconds;
    if (!_baselineSaved && second >= 1) {
      _saveBaseline(second, durationSeconds);
    }
    _maybeSaveProgress(second, durationSeconds);
  }

  void _onVideoChanged() {
    final controller = _videoController;
    if (controller == null) return;
    final value = controller.value;
    if (!value.isInitialized || value.duration.inSeconds <= 0) return;
    final second = value.position.inSeconds;
    final durationSeconds = value.duration.inSeconds;
    final progress = (second / durationSeconds).clamp(0.0, 1.0);
    if (second != _lastUiSecond && mounted) {
      _lastUiSecond = second;
      _progress.value = progress;
    }

    if (widget.arguments.trackProgress &&
        !_baselineSaved &&
        second >= 1 &&
        value.isPlaying) {
      _saveBaseline(second, durationSeconds);
    }

    _lastPositionSeconds = second;
    _lastDurationSeconds = durationSeconds;
    if (widget.arguments.trackProgress) {
      _maybeSaveProgress(second, durationSeconds);
    }
  }

  /// Records where the student started, once per lecture. The write is quiet:
  /// it awards nothing and it is not the save the student is told about.
  /// A failed save is retried while the student keeps watching: the rules
  /// bound a completion claim by the clock, so a claim refused for arriving
  /// too early (a seek, a fast playback, a slow baseline write) succeeds on
  /// its own once enough real time has passed. One attempt per quarter
  /// minute is plenty and keeps a refused write from spamming Firestore.
  void _maybeSaveProgress(int positionSeconds, int durationSeconds) {
    if (durationSeconds <= 0 || _isSavingProgress) return;
    final percent = positionSeconds / durationSeconds;
    if (percent < 0.8) return;
    // The 80% save opens the quiz; the finish-line save is separate, so
    // attendance (100%) has a stored percent that actually reached the
    // end instead of wherever the student was at 80%.
    final atFinish = percent >= attendanceWatchGate;
    if (_progressSaved && (!atFinish || _finalProgressSaved)) return;
    final last = _lastProgressAttemptAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 15) &&
        !atFinish) {
      return;
    }
    _saveProgress(positionSeconds, durationSeconds, announce: !_progressSaved);
  }

  Future<void> _saveBaseline(int positionSeconds, int durationSeconds) async {
    if (_baselineInFlight) return;
    final last = _lastBaselineAttemptAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 10)) {
      return;
    }
    _baselineInFlight = true;
    _lastBaselineAttemptAt = DateTime.now();
    final known = ref.read(studentLectureProgressProvider).asData?.value;
    if (known != null && known.containsKey(widget.arguments.lectureId)) {
      _baselineSaved = true;
      _baselineInFlight = false;
      return;
    }
    try {
      await ref
          .read(lectureContentRepositoryProvider)
          .saveStudentProgress(
            lectureId: widget.arguments.lectureId,
            lastPositionSeconds: positionSeconds,
            durationSeconds: durationSeconds,
          );
      _baselineSaved = true;
      ref
          .read(studentLectureProgressProvider.notifier)
          .recordLocal(
            LectureProgress(
              lectureId: widget.arguments.lectureId,
              watchedPercent: durationSeconds <= 0
                  ? 0
                  : positionSeconds / durationSeconds,
              lastPositionSeconds: positionSeconds,
              durationSeconds: durationSeconds,
              completed: false,
            ),
          );
    } on AppFailure {
      // Best effort, but not one-shot: a baseline that never lands makes the
      // completion write a create past the finish line, which the rules
      // refuse, and the next lecture would stay locked forever. The next
      // position tick retries it (throttled above).
    } finally {
      _baselineInFlight = false;
    }
  }

  Future<void> _saveProgress(
    int positionSeconds,
    int durationSeconds, {
    bool announce = true,
  }) async {
    _progressSaveAttempted = true;
    _lastProgressAttemptAt = DateTime.now();
    setState(() => _isSavingProgress = true);
    try {
      await ref
          .read(lectureContentRepositoryProvider)
          .saveStudentProgress(
            lectureId: widget.arguments.lectureId,
            lastPositionSeconds: positionSeconds,
            durationSeconds: durationSeconds,
          );
      _progressSaved = true;
      if (durationSeconds > 0 &&
          positionSeconds / durationSeconds >= attendanceWatchGate) {
        _finalProgressSaved = true;
      }
      ref
          .read(studentLectureProgressProvider.notifier)
          .recordLocal(
            LectureProgress(
              lectureId: widget.arguments.lectureId,
              watchedPercent: durationSeconds <= 0
                  ? 0
                  : positionSeconds / durationSeconds,
              lastPositionSeconds: positionSeconds,
              durationSeconds: durationSeconds,
              completed: true,
            ),
          );
      final awardedPoints = announce ? await _awardLectureXp() : null;
      var hasQuiz = false;
      try {
        hasQuiz = (await ref.read(
          lectureQuizzesProvider(widget.arguments.lectureId).future,
        )).isNotEmpty;
      } catch (_) {
        hasQuiz = false;
      }
      if (mounted && announce) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                [
                  hasQuiz
                      ? 'أنت عديت 80% من المحاضرة، دلوقتي تقدر تفتح الكويز'
                      : 'أحسنت! أكملت 80٪ من الفيديو، فُتحت المحاضرة التالية.',
                  if (awardedPoints != null)
                    'ربحت ${xpPointsLabel(awardedPoints)}.',
                ].join(' '),
              ),
            ),
          );
      }
    } on AppFailure catch (failure) {
      if (mounted && announce) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(failure.message)));
      }
    } finally {
      if (mounted) setState(() => _isSavingProgress = false);
    }
  }

  /// XP rides along with the saved progress: if awarding fails, the lecture is
  /// still unlocked and the student keeps watching, so this never throws.
  Future<int?> _awardLectureXp() async {
    try {
      final award = await ref
          .read(xpRepositoryProvider)
          .awardForLecture(widget.arguments.lectureId);
      if (award == null) return null;
      ref.read(studentXpProvider.notifier).recordAward(award);
      return award.points;
    } on AppFailure {
      return null;
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    _videoController?.removeListener(_onVideoChanged);
    _chewieController?.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Screenshots and screen recording are blocked for exactly as long as
    // this screen is open, and nowhere else in the app. The scope clears
    // the flag when the screen leaves; a second phone pointed at the
    // screen is beyond what any window flag can stop.
    return SecureScreenScope(
      child: Scaffold(
        appBar: AppBar(title: const Text('فيديو المحاضرة')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    if (_youtubeId != null)
                      YoutubeLecturePlayer(
                        videoId: _youtubeId!,
                        // The watermark carries the student's code only —
                        // never the name. A preview that is not tracking a
                        // student (a teacher's) passes no code and the
                        // player shows its brand fallback instead.
                        studentCode: widget.arguments.trackProgress
                            ? ref
                                  .watch(currentStudentProvider)
                                  .asData
                                  ?.value
                                  .activationCode
                            : null,
                        onPosition: widget.arguments.trackProgress
                            ? _onEmbeddedPosition
                            : null,
                      )
                    else
                      AspectRatio(
                        aspectRatio: 16 / 9,
                        child: ColoredBox(
                          color: Colors.black,
                          child: _linkOnly
                              ? _ExternalVideoNotice(
                                  url: widget.arguments.videoUrl,
                                  note: _linkNote,
                                )
                              : _error != null
                              ? Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(20),
                                    child: Text(
                                      _error!,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                )
                              : _chewieController == null
                              ? const Center(
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                  ),
                                )
                              : Chewie(controller: _chewieController!),
                        ),
                      ),
                    if (widget.arguments.trackProgress) ...[
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'تقدم المشاهدة',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          ValueListenableBuilder<double>(
                            valueListenable: _progress,
                            builder: (context, progress, _) =>
                                Text('${(progress * 100).round()}٪'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ValueListenableBuilder<double>(
                        valueListenable: _progress,
                        builder: (context, progress, _) =>
                            LinearProgressIndicator(value: progress),
                      ),
                      if (_isSavingProgress)
                        const Padding(
                          padding: EdgeInsets.only(top: 10),
                          child: Text('جارٍ حفظ تقدمك...'),
                        ),
                      if (_progressSaved)
                        const Padding(
                          padding: EdgeInsets.only(top: 10),
                          child: Text(
                            'اكتمل الفيديو المطلوب وفتحت المحاضرة التالية.',
                          ),
                        ),
                      if (_progressSaveAttempted &&
                          !_progressSaved &&
                          !_isSavingProgress)
                        TextButton(
                          onPressed: () => _saveProgress(
                            _lastPositionSeconds,
                            _lastDurationSeconds,
                          ),
                          child: const Text('إعادة محاولة حفظ التقدم'),
                        ),
                      if (_linkOnly)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: OutlinedButton.icon(
                            onPressed: _progressSaved || _savingManualCompletion
                                ? null
                                : _completeManually,
                            icon: const Icon(
                              Icons.check_circle_outline_rounded,
                            ),
                            label: Text(
                              _savingManualCompletion
                                  ? 'جارٍ الحفظ...'
                                  : 'أنهيت مشاهدة الفيديو',
                            ),
                          ),
                        ),
                      ValueListenableBuilder<double>(
                        valueListenable: _progress,
                        builder: (context, progress, _) {
                          final saved =
                              ref
                                  .watch(studentLectureProgressProvider)
                                  .asData
                                  ?.value[widget.arguments.lectureId]
                                  ?.watchedPercent ??
                              0;
                          return AttendanceFormButton(
                            lectureId: widget.arguments.lectureId,
                            watchedPercent: progress > saved ? progress : saved,
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _isAskingTeacher ? null : _askTeacher,
                        icon: const Icon(Icons.question_answer_outlined),
                        label: Text(
                          _isAskingTeacher
                              ? 'جارٍ إرسال السؤال...'
                              : 'اسأل المدرس',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A link the app cannot watch for the student: they confirm they watched
  /// it, and the same progress path runs with the whole video as watched.
  Future<void> _completeManually() async {
    setState(() => _savingManualCompletion = true);
    try {
      await _saveProgress(100, 100);
    } finally {
      if (mounted) setState(() => _savingManualCompletion = false);
    }
  }

  Future<void> _askTeacher() async {
    final controller = TextEditingController();
    try {
      final question = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('اسأل المدرس'),
          content: TextField(
            controller: controller,
            autofocus: true,
            minLines: 2,
            maxLines: 5,
            maxLength: 1000,
            decoration: const InputDecoration(
              hintText: 'اكتب سؤالك عن المحاضرة...',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('إرسال'),
            ),
          ],
        ),
      );
      if (question == null) return;
      if (question.trim().length < 3) {
        _showMessage('اكتب سؤالًا من 3 أحرف على الأقل.');
        return;
      }

      setState(() => _isAskingTeacher = true);
      await ref
          .read(lectureContentRepositoryProvider)
          .askTeacher(
            lectureId: widget.arguments.lectureId,
            question: question,
          );
      if (mounted) _showMessage('تم إرسال سؤالك للمدرس.');
    } on AppFailure catch (failure) {
      if (mounted) _showMessage(failure.message);
    } finally {
      controller.dispose();
      if (mounted) setState(() => _isAskingTeacher = false);
    }
  }

  void _showMessage(String message) => showAppMessage(context, message);
}

/// Shown when the lecture link is a web page (YouTube, Drive) rather than a
/// video file: the app cannot stream it, so it opens where it does play.
class _ExternalVideoNotice extends StatelessWidget {
  const _ExternalVideoNotice({required this.url, this.note});

  final String url;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(12),
        // A 16:9 box is short on a phone: the notice scales down rather than
        // pushing the button out of the black area.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.ondemand_video_rounded,
                color: Colors.white,
                size: 34,
              ),
              const SizedBox(height: 8),
              Text(
                note ?? 'هذا الفيديو يفتح خارج التطبيق.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(url),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: const Text('فتح الفيديو'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
