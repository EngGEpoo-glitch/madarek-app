import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:chewie/chewie.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/lecture_content_provider.dart';
import '../../../../shared/models/xp_award.dart';
import '../../../student/presentation/providers/xp_providers.dart';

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
  bool _progressSaveAttempted = false;
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    final uri = Uri.tryParse(widget.arguments.videoUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      _error = 'رابط الفيديو غير صالح.';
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
        setState(() => _error = 'تعذر تحميل الفيديو. تحقق من الرابط والاتصال.');
      }
    }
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
      setState(() => _progress = progress);
    }

    if (widget.arguments.trackProgress &&
        progress >= 0.8 &&
        !_progressSaved &&
        !_progressSaveAttempted &&
        !_isSavingProgress) {
      _saveProgress(second, durationSeconds);
    }
  }

  Future<void> _saveProgress(int positionSeconds, int durationSeconds) async {
    _progressSaveAttempted = true;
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
      ref.invalidate(studentLectureProgressProvider);
      final awardedPoints = await _awardLectureXp();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                awardedPoints == null
                    ? 'أحسنت! أكملت 80٪ من الفيديو، فُتحت المحاضرة التالية.'
                    : 'أحسنت! أكملت 80٪ من الفيديو، فُتحت المحاضرة التالية. '
                          'ربحت ${xpPointsLabel(awardedPoints)}.',
              ),
            ),
          );
      }
    } on AppFailure catch (failure) {
      if (mounted) {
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
      ref.invalidate(studentXpProvider);
      return award.points;
    } on AppFailure {
      return null;
    }
  }

  @override
  void dispose() {
    _videoController?.removeListener(_onVideoChanged);
    _chewieController?.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('فيديو المحاضرة')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: ColoredBox(
                      color: Colors.black,
                      child: _error != null
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(18),
                                child: Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white),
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
                        Text('${(_progress * 100).round()}٪'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: _progress),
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
                          _videoController!.value.position.inSeconds,
                          _videoController!.value.duration.inSeconds,
                        ),
                        child: const Text('إعادة محاولة حفظ التقدم'),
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
    );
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
              border: OutlineInputBorder(),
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

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
