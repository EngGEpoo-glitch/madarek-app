import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/app_message.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:chewie/chewie.dart';
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/error/failures.dart';
import '../../domain/repositories/lecture_content_repository.dart';
import '../../domain/watch_progress.dart';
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

/// Playback with two separate numbers, never mixed:
///
///  * the resume point — where the student stopped, restored exactly on
///    re-entry (zero only when they stopped inside the last five
///    seconds, which counts as finished);
///  * the real watched percent — the union of stretches that actually
///    played, which the 80% quiz gate and 90% attendance gate read.
///    Seeking earns nothing and re-watching earns nothing twice.
///
/// Saving is local-first for Spark: the position and percent are recorded
/// in memory every five seconds of playback, and Firestore is synced on
/// pause, on exit, when a gate is crossed, and about every 25 seconds
/// while playing — never every tick.
class _LectureVideoPlayerPageState
    extends ConsumerState<LectureVideoPlayerPage> {
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  String? _error;
  bool _isAskingTeacher = false;

  /// The saved progress has been read and the tracker seeded. The player
  /// is not built before this, so it never flashes zero and then jumps.
  bool _progressReady = false;
  WatchTracker _tracker = WatchTracker();
  int _resumeSeconds = 0;
  int _savedDurationSeconds = 0;
  int _positionSeconds = 0;
  int _durationSeconds = 0;
  bool _wasPlaying = false;

  /// Gate state at entry, so crossing 80% announces once and a student
  /// who arrived already past it is not announced at again.
  bool _quizGateAnnounced = false;
  bool _attendanceCrossingSynced = false;
  bool _syncInFlight = false;
  bool _syncFailed = false;
  bool _dirtySinceSync = false;
  DateTime? _lastLocalSaveAt;
  DateTime? _lastSyncAt;
  bool _savingManualCompletion = false;

  /// Captured while the page is alive, because the exit sync in
  /// [dispose] must not read providers through a disposing element.
  LectureContentRepository? _repository;
  StudentLectureProgressNotifier? _progressNotifier;

  /// Real watched percent for the bar and label. A notifier, so the
  /// per-second tick rebuilds those widgets instead of the whole page
  /// (player, buttons and all) on a weak phone.
  final ValueNotifier<double> _progress = ValueNotifier(0);

  /// Current position in seconds, for the «وقفت عند» number beside the
  /// real watched percent — the two numbers side by side, separate.
  final ValueNotifier<int> _position = ValueNotifier(0);

  /// Set when the link cannot be played inside the app. YouTube, Drive and
  /// other page links answer with HTML, not a video stream, so the player
  /// cannot open them; the screen offers the link instead of a dead player.
  bool _linkOnly = false;
  String? _linkNote;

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
      _progressReady = true;
      return;
    }

    // A YouTube lecture plays inside the app. Only links that are a web page
    // with no video of their own (Drive, Vimeo, Facebook) fall through to the
    // notice that offers to open them.
    final youtubeId = youtubeVideoId(widget.arguments.videoUrl);
    if (youtubeId != null) {
      _youtubeId = youtubeId;
    } else if (_isPageLink(widget.arguments.videoUrl)) {
      _linkOnly = true;
      _linkNote = uri.host.contains('youtu')
          ? 'الرابط على يوتيوب، فيفتح خارج التطبيق.'
          : 'هذا الرابط يفتح خارج التطبيق.';
    } else {
      _videoController = VideoPlayerController.networkUrl(uri);
    }

    if (widget.arguments.trackProgress) {
      _loadSavedProgress();
    } else {
      _progressReady = true;
      if (_videoController != null) _initializePlayer();
    }
  }

  /// Reads the saved progress once (the provider already holds it from the
  /// dashboard, so this is normally no extra Firestore read), seeds the
  /// real-watched tracker and the resume point, and only then builds the
  /// player — time, bar and percent start at the saved values.
  Future<void> _loadSavedProgress() async {
    LectureProgress? saved;
    try {
      final all = await ref
          .read(studentLectureProgressProvider.future)
          .timeout(const Duration(seconds: 5));
      saved = all[widget.arguments.lectureId];
    } catch (_) {
      // A progress read that fails must not lock the lecture itself: play
      // from the start this once, and the next sync re-reads the stored
      // credit in its transaction before writing, so nothing is lost.
      saved = null;
    }
    if (!mounted) return;
    if (saved != null) {
      _savedDurationSeconds = saved.durationSeconds;
      _durationSeconds = saved.durationSeconds;
      _tracker = WatchTracker(
        seededPercent: saved.watchedPercent,
        seededIntervals: saved.watchedIntervals,
        durationSeconds: saved.durationSeconds,
      );
      _resumeSeconds = resumePositionSeconds(
        lastPositionSeconds: saved.lastPositionSeconds,
        durationSeconds: saved.durationSeconds,
      );
      _positionSeconds = _resumeSeconds;
      _position.value = _resumeSeconds;
      _progress.value = _tracker.percent(saved.durationSeconds);
      _quizGateAnnounced = saved.watchedPercent >= 0.8;
      _attendanceCrossingSynced = saved.watchedPercent >= attendanceWatchGate;
    }
    setState(() => _progressReady = true);
    if (_videoController != null) _initializePlayer();
  }

  Future<void> _initializePlayer() async {
    try {
      final controller = _videoController!;
      await controller.initialize();
      final duration = controller.value.duration.inSeconds;
      if (duration > 0) _durationSeconds = duration;
      // Resume before the first frame plays: seek, then play, so the
      // student never sees or hears the start they already passed.
      final resume = resumePositionSeconds(
        lastPositionSeconds: _resumeSeconds,
        durationSeconds: duration,
      );
      if (resume > 0) {
        await controller.seekTo(Duration(seconds: resume));
        _positionSeconds = resume;
        _position.value = resume;
      }
      controller.addListener(_onVideoChanged);
      _chewieController = ChewieController(
        videoPlayerController: controller,
        autoPlay: true,
        allowFullScreen: true,
        // Mute lives in chewie's own bar for file lectures; a volume
        // slider would need custom controls, which is not simple here.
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

  void _onEmbeddedPosition(int second, int durationSeconds, bool isPlaying) {
    _onTick(second, durationSeconds, isPlaying);
  }

  void _onVideoChanged() {
    final controller = _videoController;
    if (controller == null) return;
    final value = controller.value;
    if (!value.isInitialized || value.duration.inSeconds <= 0) return;
    _onTick(
      value.position.inSeconds,
      value.duration.inSeconds,
      value.isPlaying,
    );
  }

  /// One player tick, whichever player sent it. A small forward step
  /// while playing is credited as really watched; a seek, a rewind and a
  /// pause earn nothing. The resume point always follows the position.
  void _onTick(int second, int durationSeconds, bool isPlaying) {
    if (durationSeconds > 0) _durationSeconds = durationSeconds;
    if (_durationSeconds <= 0) return;
    _tracker.observe(second, isPlaying: isPlaying);
    _positionSeconds = second;
    if (_position.value != second) _position.value = second;
    final percent = _tracker.percent(_durationSeconds);
    if (_progress.value != percent) _progress.value = percent;
    if (!widget.arguments.trackProgress) return;

    _dirtySinceSync = true;
    final now = DateTime.now();
    // Local save every five seconds of playback: memory only, no
    // Firestore write, so the dashboard and gates see current numbers
    // the moment the student leaves.
    if (isPlaying &&
        (_lastLocalSaveAt == null ||
            now.difference(_lastLocalSaveAt!) >= const Duration(seconds: 5))) {
      _lastLocalSaveAt = now;
      _recordLocal();
    }
    // Firestore sync: on pause, when a gate is crossed, and about every
    // 25 seconds while playing. The first tick also syncs, creating the
    // baseline document the rules measure the clock against — a first
    // document that arrives already past a gate is refused, so it must
    // exist from the start.
    final crossedQuizGate = percent >= 0.8 && !_quizGateAnnounced;
    final crossedAttendance =
        percent >= attendanceWatchGate && !_attendanceCrossingSynced;
    if (crossedAttendance) _attendanceCrossingSynced = true;
    if ((_wasPlaying && !isPlaying) ||
        crossedQuizGate ||
        _lastSyncAt == null ||
        (isPlaying &&
            now.difference(_lastSyncAt!) >= const Duration(seconds: 25))) {
      unawaited(_syncProgress(announceGate: crossedQuizGate));
    } else if (crossedAttendance && _dirtySinceSync) {
      // Attendance reads the stored percent server-side, so the crossing
      // syncs promptly instead of waiting for the next periodic one.
      unawaited(_syncProgress());
    }
    _wasPlaying = isPlaying;
  }

  void _recordLocal() {
    if (_durationSeconds <= 0) return;
    (_progressNotifier ??= ref.read(studentLectureProgressProvider.notifier))!
        .recordLocal(
          LectureProgress(
            lectureId: widget.arguments.lectureId,
            watchedPercent: _tracker.percent(_durationSeconds),
            lastPositionSeconds: _positionSeconds,
            durationSeconds: _durationSeconds,
            completed: _tracker.percent(_durationSeconds) >= 0.8,
            watchedIntervals: _tracker.intervals,
          ),
        );
  }

  /// One Firestore sync of resume point + real watched credit. Quiet
  /// unless it is the sync that crosses the 80% quiz gate.
  Future<void> _syncProgress({bool announceGate = false}) async {
    if (!widget.arguments.trackProgress ||
        _syncInFlight ||
        _durationSeconds <= 0) {
      return;
    }
    _syncInFlight = true;
    _lastSyncAt = DateTime.now();
    final position = _positionSeconds;
    final duration = _durationSeconds;
    final percent = _tracker.percent(duration);
    final intervals = _tracker.intervals;
    try {
      await (_repository ??= ref.read(lectureContentRepositoryProvider))!
          .saveStudentProgress(
            lectureId: widget.arguments.lectureId,
            lastPositionSeconds: position,
            durationSeconds: duration,
            watchedPercent: percent,
            watchedIntervals: intervals,
          );
      _dirtySinceSync = _positionSeconds != position;
      _syncFailed = false;
      _recordLocal();
      if (announceGate && percent >= 0.8 && !_quizGateAnnounced) {
        _quizGateAnnounced = true;
        await _announceQuizGate();
      }
    } on AppFailure catch (failure) {
      // A refused sync (the rules' clock, a dropped connection) is not
      // the end: the credit stays in the tracker and the next pause,
      // periodic sync or exit retries it. Only the gate announcement
      // tells the student, because that is the one they are waiting on.
      _syncFailed = true;
      if (mounted && announceGate) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(failure.message)));
      }
    } finally {
      _syncInFlight = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _announceQuizGate() async {
    final awardedPoints = await _awardLectureXp();
    var hasQuiz = false;
    try {
      hasQuiz = (await ref.read(
        lectureQuizzesProvider(widget.arguments.lectureId).future,
      )).isNotEmpty;
    } catch (_) {
      hasQuiz = false;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            [
              hasQuiz
                  ? 'شاهدت 80% من المحاضرة فعليًا، دلوقتي تقدر تفتح الكويز'
                  : 'أحسنت! شاهدت 80٪ من الفيديو فعليًا، فُتحت المحاضرة التالية.',
              if (awardedPoints != null)
                'ربحت ${xpPointsLabel(awardedPoints)}.',
            ].join(' '),
          ),
        ),
      );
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
    // Exit sync: the resume point and credit land even when the student
    // leaves mid-playback without pausing. Best effort — the local record
    // already holds the numbers, and a failed write retries next visit
    // from the stored credit.
    if (widget.arguments.trackProgress &&
        _progressReady &&
        _durationSeconds > 0 &&
        _dirtySinceSync) {
      _recordLocal();
      unawaited(
        (_repository ??= ref.read(lectureContentRepositoryProvider))!
            .saveStudentProgress(
              lectureId: widget.arguments.lectureId,
              lastPositionSeconds: _positionSeconds,
              durationSeconds: _durationSeconds,
              watchedPercent: _tracker.percent(_durationSeconds),
              watchedIntervals: _tracker.intervals,
            )
            .catchError((_) {}),
      );
    }
    _progress.dispose();
    _position.dispose();
    _videoController?.removeListener(_onVideoChanged);
    _chewieController?.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.arguments.trackProgress) {
      _repository ??= ref.read(lectureContentRepositoryProvider);
      _progressNotifier ??= ref.read(studentLectureProgressProvider.notifier);
    }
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
                    if (!_progressReady)
                      const AspectRatio(
                        aspectRatio: 16 / 9,
                        child: ColoredBox(
                          color: Colors.black,
                          child: Center(
                            child: CircularProgressIndicator(
                              color: Colors.white,
                            ),
                          ),
                        ),
                      )
                    else if (_youtubeId != null)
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
                        initialPositionSeconds: _resumeSeconds,
                        initialDurationSeconds: _savedDurationSeconds,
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
                      // الرقمان منفصلان: مكان الاستئناف، وأعلى مشاهدة
                      // حقيقية. التقديم بيحرّك الأول بس، والتاني بيتحرك
                      // بالمشاهدة الفعلية بس.
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'تقدم المشاهدة',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          ValueListenableBuilder<int>(
                            valueListenable: _position,
                            builder: (context, position, _) => Text(
                              'وقفت عند ${positionClockLabel(position)}',
                            ),
                          ),
                          const SizedBox(width: 12),
                          ValueListenableBuilder<double>(
                            valueListenable: _progress,
                            builder: (context, progress, _) => Text(
                              'شاهدت فعليًا ${(progress * 100).round()}٪',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ValueListenableBuilder<double>(
                        valueListenable: _progress,
                        builder: (context, progress, _) =>
                            LinearProgressIndicator(value: progress),
                      ),
                      ValueListenableBuilder<double>(
                        valueListenable: _progress,
                        builder: (context, progress, _) {
                          if (progress < 0.8) return const SizedBox.shrink();
                          return const Padding(
                            padding: EdgeInsets.only(top: 10),
                            child: Text(
                              'عديت 80٪ مشاهدة حقيقية — الكويز والمحاضرة '
                              'التالية مفتوحين حسب قواعد المحاضرة.',
                            ),
                          );
                        },
                      ),
                      if (_syncFailed)
                        TextButton(
                          onPressed: () => _syncProgress(
                            announceGate:
                                _progress.value >= 0.8 && !_quizGateAnnounced,
                          ),
                          child: const Text('إعادة محاولة حفظ التقدم'),
                        ),
                      if (_linkOnly)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: OutlinedButton.icon(
                            onPressed: _savingManualCompletion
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
      if (_durationSeconds <= 0) _durationSeconds = 100;
      _tracker.creditWholeLecture(_durationSeconds);
      _positionSeconds = _durationSeconds;
      _position.value = _positionSeconds;
      _progress.value = _tracker.percent(_durationSeconds);
      _dirtySinceSync = true;
      await _syncProgress(announceGate: !_quizGateAnnounced);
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
