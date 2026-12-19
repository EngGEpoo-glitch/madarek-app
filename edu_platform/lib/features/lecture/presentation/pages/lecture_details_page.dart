import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/borhan_theme.dart';

import '../../../../core/widgets/app_message.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/lecture_content_provider.dart';
import '../../../../core/providers/auth_provider.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/lecture.dart';
import '../../../../shared/models/lecture_file.dart';
import '../../../../shared/models/lecture_quiz.dart';
import 'lecture_video_player_page.dart';
import '../widgets/edit_lecture_title.dart';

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

class _LectureDetails extends ConsumerWidget {
  const _LectureDetails({
    required this.lecture,
    required this.isTeacher,
    required this.role,
  });

  final Lecture lecture;
  final bool isTeacher;
  final UserRole role;

  Future<void> _editTitle(BuildContext context, WidgetRef ref) async {
    final saved = await showEditLectureTitleDialog(context, lecture: lecture);
    if (!saved || !context.mounted) return;
    ref.invalidate(lectureByIdProvider(lecture.id));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('اتحفظ عنوان المحاضرة.')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: RoleDashboard(
        role: role,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Row(
                children: [
                  Icon(
                  Icons.menu_book_rounded,
                  color: BorhanColors.of(context).blue,
                ),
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
                        if (lecture.grade > 0)
                          Text(
                            'الصف ${lecture.grade}',
                            style: TextStyle(
                              color: BorhanColors.of(context).muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  // A typo in a title used to be permanent: the rules allow the
                  // title to change now, and this is the way to change it.
                  if (isTeacher)
                    IconButton(
                      key: const Key('edit-lecture-title-action'),
                      tooltip: 'تعديل عنوان المحاضرة',
                      icon: const Icon(Icons.edit_rounded),
                      onPressed: () => _editTitle(context, ref),
                    ),
                ],
              ),
            ),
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

class _VideoTab extends ConsumerStatefulWidget {
  const _VideoTab({required this.lecture, required this.isTeacher});

  final Lecture lecture;
  final bool isTeacher;

  @override
  ConsumerState<_VideoTab> createState() => _VideoTabState();
}

class _VideoTabState extends ConsumerState<_VideoTab> {
  late final TextEditingController _urlController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.lecture.videoUrl ?? '');
  }

  @override
  void dispose() {
    _urlController.dispose();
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
            label: _isSaving ? 'جارٍ الحفظ...' : 'حفظ رابط الفيديو',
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
          .saveVideoUrl(widget.lecture.id, _urlController.text);
      ref.invalidate(lectureByIdProvider(widget.lecture.id));
      _showMessage('تم حفظ رابط الفيديو.');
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
                    // The pilot takes material as a link the teacher already
                    // keeps. Nothing is uploaded, so the empty state asks for a
                    // link instead of promising an upload the app cannot do.
                    icon: Icons.link_rounded,
                    title: 'لا توجد ملفات بعد',
                    subtitle: widget.isTeacher
                        ? 'ضيف لينك ملف من درايف، وطلابك هيلاقوه هنا.'
                        : 'ستظهر ملفات المحاضرة هنا.',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: items.length,
                    itemBuilder: (context, index) => _LectureFileTile(
                      file: items[index],
                      onOpenLink: () => _openLink(items[index]),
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
  const _LectureFileTile({required this.file, this.onOpenLink});

  final LectureFile file;
  final VoidCallback? onOpenLink;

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
          trailing: const Icon(Icons.open_in_new_rounded),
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
                    for (final quiz in items)
                      _QuizTile(
                        quiz: quiz,
                        onTap: isTeacher
                            ? null
                            : () => context.push('/quizzes/${quiz.id}'),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _QuizTile extends StatelessWidget {
  const _QuizTile({required this.quiz, this.onTap});

  final LectureQuiz quiz;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: BorhanColors.of(context).inset,
          child: Icon(
            Icons.quiz_rounded,
            color: BorhanColors.of(context).goldText,
          ),
        ),
        title: Text(
          quiz.title,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${quiz.type.label} • ${quiz.timeLimitMinutes} دقيقة • ${quiz.totalScore} درجة',
        ),
        trailing: onTap == null ? null : const Icon(Icons.chevron_left_rounded),
        onTap: onTap,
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
