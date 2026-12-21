import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/borhan_theme.dart';

import '../../../../core/widgets/app_message.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/lecture_content_provider.dart';
import '../../../../core/providers/lecture_provider.dart';
import '../../../../core/providers/auth_provider.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/lecture.dart';
import '../../../../shared/models/lecture_file.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../../domain/lecture_gate.dart';
import '../../domain/lecture_timeline.dart';
import '../widgets/lecture_timeline.dart';
import '../widgets/owner_item_actions.dart';
import 'lecture_video_player_page.dart';

class LectureDetailsPage extends ConsumerWidget {
  const LectureDetailsPage({super.key, required this.lectureId});

  final String lectureId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lecture = ref.watch(lectureByIdProvider(lectureId));
    final user = ref.watch(authControllerProvider);
    final isTeacher = user?.role == UserRole.teacher;

    return lecture.when(
      loading: () => RoleDashboard(
        role: user?.role ?? UserRole.student,
        child: const LoadingView(),
      ),
      error: (error, stackTrace) => RoleDashboard(
        role: user?.role ?? UserRole.student,
        child: ErrorView(
          message: error is AppFailure
              ? error.message
              : 'تعذر تحميل بيانات المحاضرة.',
          onRetry: () => ref.invalidate(lectureByIdProvider(lectureId)),
        ),
      ),
      data: (item) => _LectureDetails(
        lecture: item,
        isTeacher: isTeacher,
        role: user?.role ?? UserRole.student,
      ),
    );
  }
}

class _LectureDetails extends StatelessWidget {
  const _LectureDetails({
    required this.lecture,
    required this.isTeacher,
    required this.role,
  });

  final Lecture lecture;
  final bool isTeacher;
  final UserRole role;

  @override
  Widget build(BuildContext context) {
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Row(
        children: [
          Icon(Icons.menu_book_rounded, color: BorhanColors.of(context).blue),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lecture.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
                Text(
                  'الصف ${lecture.grade}',
                  style: TextStyle(color: BorhanColors.of(context).muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    // The student sees the lecture as a timeline: video, quick quiz, exam,
    // files, next lecture — each locked, current or done by the same gate
    // rules as before. The teacher keeps the working tabs (video link,
    // file links, creating assessments); nothing is hidden from either.
    if (!isTeacher) {
      return RoleDashboard(
        role: role,
        child: Column(
          children: [
            header,
            Expanded(child: _StudentLectureTimeline(lecture: lecture)),
          ],
        ),
      );
    }

    return DefaultTabController(
      length: 2,
      child: RoleDashboard(
        role: role,
        child: Column(
          children: [
            header,
            const TabBar(
              tabs: [
                Tab(text: 'الفيديو'),
                Tab(text: 'الملفات'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _VideoTab(lecture: lecture, isTeacher: isTeacher),
                  _LectureFilesTab(lectureId: lecture.id, isTeacher: isTeacher),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The student's lecture timeline. Reads the same providers the old tabs
/// read (progress, quizzes, files) plus the student's results, the passed
/// quiz gates and the lecture list for the next-lecture step — all already
/// loaded by the dashboard, so no new collection is read.
class _StudentLectureTimeline extends ConsumerWidget {
  const _StudentLectureTimeline({required this.lecture});

  final Lecture lecture;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quizzes = ref.watch(lectureQuizzesProvider(lecture.id));
    final files = ref.watch(lectureFilesProvider(lecture.id));
    final progress = ref
        .watch(studentLectureProgressProvider)
        .asData
        ?.value[lecture.id];
    final results =
        ref.watch(studentQuizResultsProvider).asData?.value ?? const [];
    final passedGates =
        ref.watch(passedQuizGateLectureIdsProvider).asData?.value ??
        const <String>{};
    final lectures = ref.watch(lecturesProvider).asData?.value ?? const [];
    final index = lectures.indexWhere((item) => item.id == lecture.id);
    final nextLecture = index >= 0 && index + 1 < lectures.length
        ? lectures[index + 1]
        : null;

    if (quizzes.isLoading || files.isLoading) {
      return const LoadingView();
    }
    final quizItems = quizzes.asData?.value ?? const <LectureQuiz>[];
    final fileItems = files.asData?.value ?? const <LectureFile>[];
    final videoUrl = lecture.videoUrl?.trim() ?? '';

    final steps = lectureTimelineSteps(
      hasVideo: videoUrl.isNotEmpty,
      watchedPercent: progress?.watchedPercent ?? 0,
      videoCompleted: progress?.completed ?? false,
      quizzes: quizItems,
      results: results.where((r) => r.lectureId == lecture.id).toList(),
      quizGatePassed: passedGates.contains(lecture.id),
      fileCount: fileItems.length,
      hasNextLecture: nextLecture != null,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        LectureTimeline(
          steps: steps,
          child: (step) => switch (step.kind) {
            LectureStepKind.video =>
              videoUrl.isEmpty
                  ? null
                  : AppButton.primary(
                      label: (progress?.watchedPercent ?? 0) > 0
                          ? 'كمّل المشاهدة'
                          : 'تشغيل الفيديو',
                      icon: Icons.play_arrow_rounded,
                      onPressed: () => context.push(
                        '/lectures/${lecture.id}/video',
                        extra: VideoPlayerRouteArgs(
                          lectureId: lecture.id,
                          videoUrl: videoUrl,
                          trackProgress: true,
                        ),
                      ),
                    ),
            LectureStepKind.quiz => _AssessmentTiles(
              quizzes: quizItems.where((q) => q.type == QuizType.quiz).toList(),
              locked: step.state == LectureStepState.locked,
            ),
            LectureStepKind.exam => _AssessmentTiles(
              quizzes: quizItems.where((q) => q.type != QuizType.quiz).toList(),
              locked: step.state == LectureStepState.locked,
            ),
            LectureStepKind.files => Column(
              children: [
                for (final file in fileItems)
                  _LectureFileTile(
                    file: file,
                    onOpenLink: () => _openFileLink(context, file),
                  ),
              ],
            ),
            LectureStepKind.nextLecture =>
              nextLecture == null || step.state == LectureStepState.locked
                  ? null
                  : AppButton.secondary(
                      label: nextLecture.title,
                      icon: Icons.arrow_forward_rounded,
                      onPressed: () =>
                          context.push('/lectures/${nextLecture.id}'),
                    ),
          },
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => context.push('/chat/technical-support'),
          icon: const Icon(Icons.support_agent_outlined),
          label: const Text('الدعم الفني'),
        ),
      ],
    );
  }

  Future<void> _openFileLink(BuildContext context, LectureFile file) async {
    final url = file.url;
    if (url == null) return;
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && context.mounted) {
      showAppMessage(context, 'تعذر فتح اللينك.');
    }
  }
}

class _AssessmentTiles extends StatelessWidget {
  const _AssessmentTiles({required this.quizzes, required this.locked});

  final List<LectureQuiz> quizzes;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final quiz in quizzes)
          _QuizTile(
            quiz: quiz,
            locked: locked,
            onTap: locked ? null : () => context.push('/quizzes/${quiz.id}'),
          ),
      ],
    );
  }
}

class _VideoTab extends ConsumerStatefulWidget {
  const _VideoTab({required this.lecture, required this.isTeacher});

  final Lecture lecture;
  final bool isTeacher;

  @override
  ConsumerState<_VideoTab> createState() => _VideoTabState();
}

class _VideoTabState extends ConsumerState<_VideoTab> {
  late final TextEditingController _urlController;
  late final TextEditingController _titleController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.lecture.videoUrl ?? '');
    _titleController = TextEditingController(text: widget.lecture.title);
  }

  @override
  void dispose() {
    _urlController.dispose();
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final videoUrl = widget.lecture.videoUrl?.trim() ?? '';
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (widget.isTeacher) ...[
          TextField(
            key: const Key('lecture-title-field'),
            controller: _titleController,
            decoration: const InputDecoration(
              labelText: 'عنوان المحاضرة',
              prefixIcon: Icon(Icons.menu_book_rounded),
            ),
          ),
          const SizedBox(height: 12),
          // The grade is shown locked, with the reason on the field itself:
          // the students who see this lecture, its place in the sequence
          // and the gates between lectures are all keyed to the grade, so
          // moving it would move the lecture away from its own students.
          TextFormField(
            key: const Key('lecture-grade-field'),
            initialValue: 'الصف ${widget.lecture.grade}',
            enabled: false,
            decoration: const InputDecoration(
              labelText: 'الصف الدراسي (مقفول)',
              prefixIcon: Icon(Icons.lock_rounded),
              helperText:
                  'الصف ما بيتغيّرش بعد الإنشاء، لأن الطلاب والترتيب '
                  'والبوابات مربوطين بيه.',
              helperMaxLines: 2,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _urlController,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'رابط الفيديو (HLS أو MP4)',
              hintText: 'https://...',
              prefixIcon: Icon(Icons.link_rounded),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => _urlController.text =
                  'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
              icon: const Icon(Icons.science_outlined),
              label: const Text('استخدام رابط HLS تجريبي'),
            ),
          ),
          AppButton.primary(
            label: _isSaving ? 'جارٍ الحفظ...' : 'حفظ تعديل المحاضرة',
            icon: Icons.save_outlined,
            onPressed: _isSaving ? null : _saveUrl,
          ),
          const SizedBox(height: 18),
        ],
        if (videoUrl.isEmpty)
          const _LectureEmptyState(
            icon: Icons.ondemand_video_outlined,
            title: 'لا يوجد فيديو مضاف',
            subtitle: 'أضف رابط فيديو للمحاضرة ليظهر هنا.',
          )
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Icon(
                    Icons.play_circle_outline_rounded,
                    size: 52,
                    color: BorhanColors.of(context).blue,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    widget.isTeacher ? 'معاينة الفيديو' : 'فيديو المحاضرة',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  AppButton.primary(
                    label: 'تشغيل الفيديو',
                    icon: Icons.play_arrow_rounded,
                    onPressed: () => context.push(
                      '/lectures/${widget.lecture.id}/video',
                      extra: VideoPlayerRouteArgs(
                        lectureId: widget.lecture.id,
                        videoUrl: videoUrl,
                        trackProgress: !widget.isTeacher,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => context.push('/chat/technical-support'),
          icon: const Icon(Icons.support_agent_outlined),
          label: const Text('الدعم الفني'),
        ),
        const SizedBox(height: 8),
        _LectureQuizzesTab(
          lecture: widget.lecture,
          isTeacher: widget.isTeacher,
        ),
      ],
    );
  }

  Future<void> _saveUrl() async {
    setState(() => _isSaving = true);
    try {
      await ref
          .read(lectureContentRepositoryProvider)
          .updateLecture(
            lectureId: widget.lecture.id,
            title: _titleController.text,
            videoUrl: _urlController.text,
          );
      ref.invalidate(lectureByIdProvider(widget.lecture.id));
      ref.invalidate(lecturesProvider);
      _showMessage('تم حفظ تعديل المحاضرة.');
    } on AppFailure catch (failure) {
      _showMessage(failure.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showMessage(String message) => showAppMessage(context, message);
}

class _LectureFilesTab extends ConsumerStatefulWidget {
  const _LectureFilesTab({required this.lectureId, required this.isTeacher});

  final String lectureId;
  final bool isTeacher;

  @override
  ConsumerState<_LectureFilesTab> createState() => _LectureFilesTabState();
}

class _LectureFilesTabState extends ConsumerState<_LectureFilesTab> {
  @override
  Widget build(BuildContext context) {
    final files = ref.watch(lectureFilesProvider(widget.lectureId));
    return Column(
      children: [
        if (widget.isTeacher)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // The pilot takes material as a link the teacher already keeps:
                // nothing is uploaded, Storage is not involved, and the rules
                // refuse an upload as well, so there is no button to show.
                AppButton.primary(
                  label: 'إضافة لينك ملف (درايف)',
                  icon: Icons.link_rounded,
                  onPressed: _addFileLink,
                ),
              ],
            ),
          ),
        Expanded(
          child: files.when(
            loading: () => const LoadingView(),
            error: (error, stackTrace) => ErrorView(
              message: error is AppFailure
                  ? error.message
                  : 'تعذر تحميل ملفات المحاضرة.',
              onRetry: () =>
                  ref.invalidate(lectureFilesProvider(widget.lectureId)),
            ),
            data: (items) => items.isEmpty
                ? _LectureEmptyState(
                    icon: Icons.picture_as_pdf_outlined,
                    title: 'لا توجد ملفات بعد',
                    subtitle: widget.isTeacher
                        ? 'ارفع ملف PDF لمشاركته مع طلابك.'
                        : 'ستظهر ملفات المحاضرة هنا.',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: items.length,
                    itemBuilder: (context, index) => _LectureFileTile(
                      file: items[index],
                      onOpenLink: () => _openLink(items[index]),
                      onEdit: widget.isTeacher && items[index].isLink
                          ? () => _editFileLink(items[index])
                          : null,
                      onDelete: widget.isTeacher
                          ? () => _deleteFileLink(items[index])
                          : null,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  /// Asks for the file's name and its link, then saves the link only. Nothing
  /// is uploaded: the teacher's file stays where it already is.
  Future<void> _addFileLink() async {
    final nameController = TextEditingController();
    final urlController = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('add-file-link'),
        title: const Text('لينك ملف'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'اسم الملف'),
            ),
            TextField(
              controller: urlController,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'لينك الملف',
                hintText: 'https://drive.google.com/...',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'الملف بيفضل على درايف، والتطبيق بيفتحه. اتأكد إن المشاركة '
              '«أي حد معاه اللينك».',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (saved != true) return;
    try {
      await ref
          .read(lectureContentRepositoryProvider)
          .addFileLink(
            lectureId: widget.lectureId,
            name: nameController.text,
            url: urlController.text,
          );
      ref.invalidate(lectureFilesProvider(widget.lectureId));
      _showMessage('اتحفظ اللينك.');
    } on AppFailure catch (failure) {
      _showMessage(failure.message);
    }
  }

  Future<void> _editFileLink(LectureFile file) async {
    final nameController = TextEditingController(text: file.name);
    final urlController = TextEditingController(text: file.url ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('edit-file-link'),
        title: const Text('تعديل لينك ملف'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'اسم الملف'),
            ),
            TextField(
              controller: urlController,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'لينك الملف',
                hintText: 'https://drive.google.com/...',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'الملف بيفضل على درايف، والتطبيق بيفتحه. اتأكد إن المشاركة '
              '«أي حد معاه اللينك».',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('حفظ التعديل'),
          ),
        ],
      ),
    );
    if (saved != true) return;
    try {
      await ref
          .read(lectureContentRepositoryProvider)
          .updateFileLink(
            lectureId: widget.lectureId,
            fileId: file.id,
            name: nameController.text,
            url: urlController.text,
          );
      ref.invalidate(lectureFilesProvider(widget.lectureId));
      _showMessage('اتحفظ التعديل.');
    } on AppFailure catch (failure) {
      _showMessage(failure.message);
    }
  }

  Future<void> _deleteFileLink(LectureFile file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف لينك الملف؟'),
        content: Text(
          '«${file.name}» هيتشال من المحاضرة ومش هيظهر للطلاب. '
          'الملف نفسه على درايف مش هيتمسح.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(lectureContentRepositoryProvider)
          .deleteFileLink(lectureId: widget.lectureId, fileId: file.id);
      ref.invalidate(lectureFilesProvider(widget.lectureId));
      _showMessage('اتحذف اللينك من المحاضرة.');
    } on AppFailure catch (failure) {
      _showMessage(failure.message);
    }
  }

  Future<void> _openLink(LectureFile file) async {
    final url = file.url;
    if (url == null) return;
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) _showMessage('تعذر فتح اللينك.');
  }

  void _showMessage(String message) => showAppMessage(context, message);
}

class _LectureFileTile extends StatelessWidget {
  const _LectureFileTile({
    required this.file,
    this.onOpenLink,
    this.onEdit,
    this.onDelete,
  });

  final LectureFile file;
  final VoidCallback? onOpenLink;

  /// The owning teacher's edit and delete, shown only in the teacher's tab.
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final sizeInMb = file.size / (1024 * 1024);
    if (file.isLink) {
      return Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: ListTile(
          key: Key('file-link-${file.id}'),
          onTap: onOpenLink,
          leading: Icon(
            Icons.link_rounded,
            color: Theme.of(context).colorScheme.primary,
          ),
          title: Text(file.name),
          subtitle: const Text('لينك — بيفتح بره التطبيق'),
          trailing: onEdit == null && onDelete == null
              ? const Icon(Icons.open_in_new_rounded)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onEdit != null)
                      IconButton(
                        key: Key('edit-file-${file.id}'),
                        tooltip: 'تعديل اللينك',
                        onPressed: onEdit,
                        icon: const Icon(Icons.edit_outlined),
                      ),
                    if (onDelete != null)
                      IconButton(
                        key: Key('delete-file-${file.id}'),
                        tooltip: 'حذف اللينك',
                        onPressed: onDelete,
                        icon: const Icon(Icons.delete_outline),
                      ),
                  ],
                ),
        ),
      );
    }
    // A file from the upload days: the app has no Storage to fetch it from, and
    // the pilot takes material as a link, so it says so instead of offering a
    // button that cannot work.
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Icon(
          Icons.picture_as_pdf_rounded,
          color: BorhanColors.of(context).muted,
        ),
        trailing: onDelete == null
            ? null
            : IconButton(
                key: Key('delete-file-${file.id}'),
                tooltip: 'حذف الملف',
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline),
              ),
        title: Text(file.name),
        subtitle: Text(
          'ملف قديم (${sizeInMb.toStringAsFixed(1)} MB) — التحميل اتوقف، '
          'اطلب من المدرس يحطه كلينك.',
        ),
      ),
    );
  }
}

class _LectureQuizzesTab extends ConsumerWidget {
  const _LectureQuizzesTab({required this.lecture, required this.isTeacher});

  final Lecture lecture;
  final bool isTeacher;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quizzes = ref.watch(lectureQuizzesProvider(lecture.id));
    final watchedPercent =
        ref
            .watch(studentLectureProgressProvider)
            .asData
            ?.value[lecture.id]
            ?.watchedPercent ??
        0;
    final quizOpen = isTeacher || quizUnlocked(watchedPercent);
    final user = ref.watch(authControllerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text(
            'الكويزات والواجبات',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
          ),
        ),
        if (isTeacher)
          AppButton.primary(
            label: 'إنشاء كويز أو امتحان أو واجب',
            icon: Icons.quiz_outlined,
            onPressed: () async {
              final created = await context.push<bool>(
                '/lectures/${lecture.id}/quizzes/new',
              );
              if (created == true) {
                ref.invalidate(lectureQuizzesProvider(lecture.id));
              }
            },
          ),
        quizzes.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(16),
            child: LinearProgressIndicator(),
          ),
          error: (error, stackTrace) => TextButton(
            onPressed: () => ref.invalidate(lectureQuizzesProvider(lecture.id)),
            child: Text(
              error is AppFailure ? error.message : 'تعذر تحميل الاختبارات.',
            ),
          ),
          data: (items) => items.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    isTeacher
                        ? 'لا توجد اختبارات بعد. أنشئ أول اختبار.'
                        : 'لا توجد اختبارات متاحة لهذه المحاضرة.',
                  ),
                )
              : Column(
                  children: [
                    if (!quizOpen)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 10),
                        child: Text(
                          'الكويز مقفول — أكمل 80٪ من فيديو المحاضرة الأول.',
                        ),
                      ),
                    for (final quiz in items)
                      _QuizTile(
                        quiz: quiz,
                        locked: !quizOpen,
                        editForTeacher: isTeacher,
                        // A teacher tapping their quiz goes to its editor;
                        // the long-press menu (open / edit / delete) is the
                        // owning teacher's alone, and open is the preview.
                        onTap: isTeacher
                            ? () => _editQuiz(context, ref, quiz)
                            : !quizOpen
                            ? null
                            : () => context.push('/quizzes/${quiz.id}'),
                        onLongPress:
                            isTeacher &&
                                user?.role == UserRole.teacher &&
                                quiz.teacherId == user?.id
                            ? () => _ownerActions(context, ref, quiz)
                            : null,
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Future<void> _ownerActions(
    BuildContext context,
    WidgetRef ref,
    LectureQuiz quiz,
  ) async {
    final action = await showOwnerItemMenu(context, title: quiz.title);
    if (!context.mounted || action == null) return;
    switch (action) {
      case OwnerItemAction.open:
        await _previewQuiz(context, quiz);
      case OwnerItemAction.edit:
        await _editQuiz(context, ref, quiz);
      case OwnerItemAction.delete:
        final confirmed = await confirmOwnerDelete(
          context,
          title: quiz.title,
          consequences: quizDeleteConsequences,
        );
        if (!confirmed || !context.mounted) return;
        try {
          await ref.read(lectureContentRepositoryProvider).deleteQuiz(quiz.id);
          ref.invalidate(lectureQuizzesProvider(lecture.id));
          ref.invalidate(lectureByIdProvider(lecture.id));
          if (context.mounted) {
            showAppMessage(context, 'حُذف الاختبار.');
          }
        } on AppFailure catch (failure) {
          if (context.mounted) showAppMessage(context, failure.message);
        }
    }
  }

  /// Quiz editing opens the real editor (batch 4): title, time,
  /// randomization, questions, answers and marks, archived by version so
  /// hand-ins and the >70% gate never change retroactively.
  Future<void> _editQuiz(
    BuildContext context,
    WidgetRef ref,
    LectureQuiz quiz,
  ) async {
    final edited = await context.push<bool>(
      '/lectures/${lecture.id}/quizzes/${quiz.id}/edit',
    );
    if (edited == true) {
      ref.invalidate(lectureQuizzesProvider(lecture.id));
    }
  }

  /// The teacher's read-only look at their own quiz: its questions and
  /// options as the student sees them. The answer key of an exam or
  /// homework never leaves its teacher-only subcollection, so it is not
  /// shown here; a practice quiz carries its answers in the document and
  /// they are marked.
  Future<void> _previewQuiz(BuildContext context, LectureQuiz quiz) {
    final colors = BorhanColors.of(context);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(BorhanRadius.sheet),
        ),
      ),
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            shrinkWrap: true,
            children: [
              Text(
                quiz.title,
                style: BorhanType.cardTitle.copyWith(color: colors.ink),
              ),
              const SizedBox(height: 4),
              Text(
                '${quiz.type.label} • ${quiz.timeLimitMinutes} دقيقة • '
                '${quiz.totalScore} درجة • ${quiz.questions.length} سؤال',
                style: BorhanType.secondary.copyWith(color: colors.muted),
              ),
              const SizedBox(height: 14),
              for (final (index, question) in quiz.questions.indexed) ...[
                Text(
                  '${index + 1}. ${question.text}',
                  style: BorhanType.body.copyWith(color: colors.ink),
                ),
                for (final option in question.options)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 4, 18, 0),
                    child: Row(
                      children: [
                        Icon(
                          option == question.correctAnswer &&
                                  question.correctAnswer.isNotEmpty
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          size: 16,
                          color:
                              option == question.correctAnswer &&
                                  question.correctAnswer.isNotEmpty
                              ? colors.success
                              : colors.muted,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            option,
                            style: BorhanType.bodySmall.copyWith(
                              color: colors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
              ],
              if (quiz.type != QuizType.quiz)
                Text(
                  'الإجابات الصحيحة محفوظة بأمان ولا تظهر هنا.',
                  style: BorhanType.secondary.copyWith(color: colors.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuizTile extends StatelessWidget {
  const _QuizTile({
    required this.quiz,
    this.onTap,
    this.onLongPress,
    this.locked = false,
    this.editForTeacher = false,
  });

  final LectureQuiz quiz;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool locked;

  /// In the teacher's list the tile is the way into the editor, so it says
  /// so with an edit mark instead of a chevron.
  final bool editForTeacher;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: BorhanColors.of(context).inset,
          child: Icon(Icons.quiz_rounded, color: BorhanColors.of(context).gold),
        ),
        title: Text(
          quiz.title,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          locked
              ? 'مقفول — أكمل 80٪ من المحاضرة'
              : '${quiz.type.label} • ${quiz.timeLimitMinutes} دقيقة • ${quiz.totalScore} درجة',
        ),
        trailing: editForTeacher
            ? IconButton(
                key: Key('edit-quiz-${quiz.id}'),
                tooltip: 'تعديل الاختبار',
                onPressed: onTap,
                icon: const Icon(Icons.edit_outlined),
              )
            : locked
            ? const Icon(Icons.lock_rounded)
            : onTap == null
            ? null
            : const Icon(Icons.chevron_left_rounded),
        onTap: onTap,
        onLongPress: onLongPress,
      ),
    );
  }
}

class _LectureEmptyState extends StatelessWidget {
  const _LectureEmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 44, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 10),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(color: BorhanColors.of(context).muted),
          ),
        ],
      ),
    ),
  );
}
