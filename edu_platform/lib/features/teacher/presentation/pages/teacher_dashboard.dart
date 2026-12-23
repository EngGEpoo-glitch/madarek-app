import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/auth_provider.dart';
import '../../../../core/providers/lecture_content_provider.dart';
import '../../../../core/providers/lecture_provider.dart';
import '../../../../core/providers/repository_providers.dart';
import '../../../../core/widgets/app_message.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/lecture.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../../../../shared/models/parent_report.dart';
import '../../../grading/presentation/providers/grading_providers.dart';
import '../../../lecture/presentation/widgets/owner_item_actions.dart';
import '../../../reports/presentation/providers/parent_reports_providers.dart';
import '../widgets/teacher_light_widgets.dart';

/// The teacher's light board: greeting, the four numbers that matter today,
/// quick actions, a preview of the students, then the lectures.
///
/// Every number comes from data the app already loads for this teacher —
/// there is no revenue or code-sales figure for a teacher in the app, so the
/// nearest real numbers stand in: lectures instead of revenue, and codes
/// already bound to a phone instead of codes sold. Counts read from a first
/// page carry a `+` while another page exists, so they never pretend to be
/// exact totals.
class TeacherDashboard extends ConsumerStatefulWidget {
  const TeacherDashboard({super.key, this.showOfflineBanner});

  /// Forces the weak-connection strip on or off (previews and tests). When
  /// null, the strip shows while one of the board's data providers failed
  /// to load — there is no shared offline widget in the app yet.
  final bool? showOfflineBanner;

  @override
  ConsumerState<TeacherDashboard> createState() => _TeacherDashboardState();
}

class _TeacherDashboardState extends ConsumerState<TeacherDashboard> {
  final _searchController = TextEditingController();
  String _query = '';
  TeacherStudentFilter _filter = TeacherStudentFilter.all;
  String? _archivingStudentId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _go(String route) {
    try {
      context.go(route);
    } on GoError {
      // Mounted without a router (tests and previews).
      return;
    }
  }

  void _push(String route) {
    try {
      context.push(route);
    } on GoError {
      return;
    }
  }

  static String _countLabel(int? count, {bool hasMore = false}) {
    if (count == null) return '—';
    return hasMore ? '$count+' : '$count';
  }

  @override
  Widget build(BuildContext context) {
    final palette = TeacherPalette.of(context);
    final teacherName = ref.watch(authControllerProvider)?.name.trim() ?? '';
    final lectures = ref.watch(lecturesProvider);
    final students = ref.watch(teacherStudentPagesProvider);
    final grading = ref.watch(gradingQueueProvider);

    final studentsState = students.asData?.value;
    final activeStudents = studentsState?.students;
    final boundCodes = activeStudents?.where((s) => s.deviceBound).length;
    final queue = grading.asData?.value;
    final waitingHomework = queue?.submissions
        .where(
          (submission) =>
              !submission.isGraded && submission.type == QuizType.homework,
        )
        .length;
    final offlineVisible =
        widget.showOfflineBanner ??
        (lectures.hasError || students.hasError || grading.hasError);

    return RoleDashboard(
      role: UserRole.teacher,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          TeacherOfflineBanner(visible: offlineVisible),
          if (offlineVisible) const SizedBox(height: 12),
          Text(
            'أهلًا بيك 👋',
            style: TeacherType.title.copyWith(color: palette.ink),
          ),
          if (teacherName.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              teacherName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TeacherType.name.copyWith(color: palette.blue),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: 'طالب نشط',
                  value: _countLabel(
                    activeStudents?.length,
                    hasMore: studentsState?.hasMore ?? false,
                  ),
                  icon: Icons.groups_rounded,
                  gradient: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatCard(
                  label: 'محاضراتي',
                  value: _countLabel(lectures.asData?.value.length),
                  icon: Icons.play_lesson_rounded,
                  iconColor: palette.blue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: 'كود مربوط بموبايل',
                  value: _countLabel(
                    boundCodes,
                    hasMore: studentsState?.hasMore ?? false,
                  ),
                  icon: Icons.key_rounded,
                  iconColor: palette.warning,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatCard(
                  label: 'واجب مستني تصحيح',
                  value: _countLabel(
                    waitingHomework,
                    hasMore: queue?.hasMore ?? false,
                  ),
                  icon: Icons.fact_check_outlined,
                  iconColor: palette.success,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'إجراءات سريعة',
            style: TeacherType.name.copyWith(color: palette.ink),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _QuickAction(
                  icon: Icons.add_circle_outline_rounded,
                  label: 'محاضرة',
                  color: palette.blue,
                  onTap: () => _push('/teacher/lectures/new'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _QuickAction(
                  icon: Icons.assignment_outlined,
                  label: 'اختبار',
                  color: palette.success,
                  onTap: () => _go('/teacher/questions'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _QuickAction(
                  icon: Icons.person_add_alt_rounded,
                  label: 'طالب',
                  color: palette.warning,
                  onTap: () => _go('/teacher/students'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _QuickAction(
                  icon: Icons.rate_review_outlined,
                  label: 'تصحيح',
                  color: palette.blue,
                  onTap: () => _go('/teacher/grading'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  'طلابك',
                  style: TeacherType.name.copyWith(color: palette.ink),
                ),
              ),
              TextButton(
                key: const Key('teacher-students-all'),
                onPressed: () => _go('/teacher/students'),
                child: Text(
                  'الكل ←',
                  style: TeacherType.body.copyWith(
                    color: palette.blue,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TeacherStudentSearchAndFilters(
            controller: _searchController,
            filter: _filter,
            onQueryChanged: (value) => setState(() => _query = value),
            onFilterChanged: (value) => setState(() => _filter = value),
          ),
          const SizedBox(height: 12),
          _studentsPreview(students),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  'محاضراتي',
                  style: TeacherType.name.copyWith(color: palette.ink),
                ),
              ),
              if (lectures.asData?.value != null)
                Text(
                  '${lectures.asData!.value.length} محاضرة',
                  style: TeacherType.small.copyWith(color: palette.locked),
                ),
            ],
          ),
          const SizedBox(height: 12),
          lectures.when(
            // Not LoadingView: it is a ListView of its own and cannot nest
            // inside this page's list.
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, stackTrace) => ErrorView(
              message: error is AppFailure
                  ? error.message
                  : 'تعذر تحميل المحاضرات.',
              onRetry: () => ref.invalidate(lecturesProvider),
            ),
            data: (items) => items.isEmpty
                ? const _EmptyTeacherLectures()
                : Column(
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        _TeacherLectureCard(lecture: items[i], number: i + 1),
                        if (i != items.length - 1) const SizedBox(height: 12),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _studentsPreview(AsyncValue<TeacherStudentsState> students) {
    return students.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stackTrace) => ErrorView(
        message: error is AppFailure ? error.message : 'تعذر تحميل الطلاب.',
        onRetry: () => ref.invalidate(teacherStudentPagesProvider),
      ),
      data: (state) {
        final all = [...state.students, ...state.archivedStudents];
        if (all.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'مفيش طلاب على حسابك لسه.',
              textAlign: TextAlign.center,
              style: TeacherType.body.copyWith(
                color: TeacherPalette.of(context).locked,
              ),
            ),
          );
        }
        final matches = all
            .where(
              (student) => teacherStudentMatches(
                student,
                query: _query,
                filter: _filter,
              ),
            )
            .take(5)
            .toList();
        if (matches.isEmpty) return const TeacherNoStudentMatch();
        return Column(
          children: [
            for (var i = 0; i < matches.length; i++) ...[
              TeacherStudentRow(
                student: matches[i],
                deleting: _archivingStudentId == matches[i].id,
                onTap: matches[i].isArchived
                    ? null
                    : () => _push('/teacher/students/${matches[i].id}/profile'),
                onDelete: matches[i].isArchived
                    ? null
                    : () => _archive(matches[i]),
              ),
              if (i != matches.length - 1) const SizedBox(height: 12),
            ],
          ],
        );
      },
    );
  }

  /// Archiving is the teacher's "delete" for a student: the record and all
  /// the student's work stay, and the student can be restored from the
  /// students page. The sheet says exactly that.
  Future<void> _archive(ParentReportStudent student) async {
    final teacher = ref.read(authControllerProvider);
    if (teacher == null) {
      showAppMessage(context, 'سجّل الدخول من جديد.');
      return;
    }
    final confirmed = await showTeacherArchiveStudentSheet(
      context,
      studentName: student.name,
    );
    if (!confirmed || !mounted) return;
    setState(() => _archivingStudentId = student.id);
    try {
      await ref
          .read(deviceBindingServiceProvider)
          .archive(studentId: student.id, teacherUid: teacher.id);
      if (!mounted) return;
      showAppMessage(context, 'تم أرشفة ${student.name}. شغله محفوظ زي ما هو.');
      ref.invalidate(teacherStudentPagesProvider);
    } on AppFailure catch (failure) {
      if (mounted) showAppMessage(context, failure.message);
    } finally {
      if (mounted) setState(() => _archivingStudentId = null);
    }
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    this.iconColor,
    this.gradient = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? iconColor;
  final bool gradient;

  @override
  Widget build(BuildContext context) {
    final palette = TeacherPalette.of(context);
    final foreground = gradient ? Colors.white : palette.ink;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: gradient
            ? const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF123A75), Color(0xFF1D529E)],
              )
            : null,
        color: gradient ? null : palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: gradient ? null : Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 24,
            color: gradient ? palette.gold : (iconColor ?? palette.blue),
          ),
          const SizedBox(height: 12),
          Text(value, style: TeacherType.title.copyWith(color: foreground)),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TeacherType.small.copyWith(
              color: gradient ? Colors.white70 : palette.locked,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TeacherPalette.of(context);
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          constraints: const BoxConstraints(minHeight: 76),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.hairline),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 54,
                height: 54,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, size: 28, color: color),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TeacherType.body.copyWith(
                  color: palette.ink,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TeacherLectureCard extends ConsumerStatefulWidget {
  const _TeacherLectureCard({required this.lecture, required this.number});

  final Lecture lecture;
  final int number;

  @override
  ConsumerState<_TeacherLectureCard> createState() =>
      _TeacherLectureCardState();
}

class _TeacherLectureCardState extends ConsumerState<_TeacherLectureCard> {
  bool _deleting = false;

  Lecture get lecture => widget.lecture;

  /// Only the teacher who owns the lecture gets the long-press menu. The
  /// dashboard already lists the teacher's own lectures, but the check is
  /// against the owner id itself, so a lecture that ever appears here from
  /// another teacher still cannot be edited or deleted from this card —
  /// and the rules refuse it server-side either way.
  bool get _isOwner {
    final user = ref.read(authControllerProvider);
    return user?.role == UserRole.teacher && lecture.teacherId == user?.id;
  }

  void _open() {
    try {
      context.push('/lectures/${lecture.id}');
    } on GoError {
      return;
    }
  }

  Future<void> _onLongPress() async {
    if (!_isOwner || _deleting) return;
    final action = await showOwnerItemMenu(context, title: lecture.title);
    if (!mounted || action == null) return;
    switch (action) {
      case OwnerItemAction.open:
        _open();
      case OwnerItemAction.edit:
        // Lecture editing lives in the lecture page's teacher tab (title,
        // video link, file links; the grade stays locked), so edit opens
        // that page.
        _open();
      case OwnerItemAction.delete:
        await _delete();
    }
  }

  Future<void> _delete() async {
    final confirmed = await showTeacherDeleteSheet(
      context,
      target: lecture.title,
      consequences: lectureDeleteConsequences,
    );
    if (!confirmed || !mounted) return;
    setState(() => _deleting = true);
    try {
      await ref
          .read(lectureContentRepositoryProvider)
          .deleteLecture(lecture.id);
      ref.invalidate(lecturesProvider);
      if (mounted) showAppMessage(context, 'حُذفت المحاضرة.');
    } on AppFailure catch (failure) {
      if (mounted) showAppMessage(context, failure.message);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = TeacherPalette.of(context);
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: _deleting ? null : _open,
        onLongPress: _deleting ? null : _onLongPress,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: palette.hairline),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.blue.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.play_lesson_rounded, color: palette.blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'المحاضرة ${widget.number}',
                      style: TeacherType.small.copyWith(color: palette.locked),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      lecture.title,
                      style: TeacherType.name.copyWith(color: palette.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'الصف ${lecture.grade}',
                      style: TeacherType.small.copyWith(color: palette.locked),
                    ),
                  ],
                ),
              ),
              if (_deleting)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(Icons.chevron_left_rounded, color: palette.locked),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyTeacherLectures extends StatelessWidget {
  const _EmptyTeacherLectures();

  @override
  Widget build(BuildContext context) {
    final palette = TeacherPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: palette.blue.withValues(alpha: 0.13),
            child: Icon(
              Icons.menu_book_outlined,
              color: palette.blue,
              size: 30,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'لم تضف أي محاضرات بعد',
            textAlign: TextAlign.center,
            style: TeacherType.name.copyWith(color: palette.ink),
          ),
          const SizedBox(height: 4),
          Text(
            'أنشئ محاضرتك الأولى وأضف روابط موادها.',
            textAlign: TextAlign.center,
            style: TeacherType.body.copyWith(color: palette.locked),
          ),
        ],
      ),
    );
  }
}
