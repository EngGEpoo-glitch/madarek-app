import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/auth_provider.dart';
import '../../../../core/providers/repository_providers.dart';
import '../../../../core/widgets/app_message.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/parent_report.dart';
import '../../../reports/presentation/providers/parent_reports_providers.dart';
import '../../../teacher_tracking/presentation/teacher_tracking_section.dart';
import '../widgets/teacher_light_widgets.dart';

/// The teacher's students and the phone each code is tied to.
///
/// A student keeps no password: their code is the credential, so the app ties
/// it to the first phone that uses it. This screen is the teacher's way out
/// when a student changes or loses a phone. Clearing the binding lets the
/// student bind one new phone on their next sign-in, and nothing else about the
/// student changes.
///
/// The trash button archives rather than deletes: the record, its work, plan
/// and code all stay, and the student can be restored from this same page.
/// Search and filters run over the pages already loaded; «عرض المزيد» reads
/// the next page, exactly as before.
class TeacherStudentsPage extends ConsumerStatefulWidget {
  const TeacherStudentsPage({super.key});

  @override
  ConsumerState<TeacherStudentsPage> createState() =>
      _TeacherStudentsPageState();
}

class _TeacherStudentsPageState extends ConsumerState<TeacherStudentsPage> {
  final _searchController = TextEditingController();
  String _query = '';
  TeacherStudentFilter _filter = TeacherStudentFilter.all;
  String? _busyStudentId;
  String? _archivingStudentId;
  String? _restoringStudentId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matches(ParentReportStudent student) =>
      teacherStudentMatches(student, query: _query, filter: _filter);

  @override
  Widget build(BuildContext context) {
    final palette = TeacherPalette.of(context);
    final students = ref.watch(teacherStudentPagesProvider);

    return RoleDashboard(
      role: UserRole.teacher,
      child: students.when(
        loading: () => const LoadingView(),
        error: (error, stackTrace) => ErrorView(
          message: error is AppFailure ? error.message : 'تعذر تحميل الطلاب.',
          onRetry: () => ref.invalidate(teacherStudentPagesProvider),
        ),
        data: (state) {
          if (state.students.isEmpty && state.archivedStudents.isEmpty) {
            return const _EmptyStudents();
          }
          final activeMatches = state.students.where(_matches).toList();
          final archivedMatches = state.archivedStudents
              .where(_matches)
              .toList();
          final noMatches = activeMatches.isEmpty && archivedMatches.isEmpty;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              Text(
                'طلابك',
                style: TeacherType.title.copyWith(color: palette.ink),
              ),
              const SizedBox(height: 4),
              Text(
                'كل كود مربوط بموبايل واحد. لو الطالب غيّر موبايله، صفّر الجهاز من هنا ويدخل من الجديد.',
                style: TeacherType.body.copyWith(color: palette.locked),
              ),
              const SizedBox(height: 12),
              TeacherStudentSearchAndFilters(
                controller: _searchController,
                filter: _filter,
                onQueryChanged: (value) => setState(() => _query = value),
                onFilterChanged: (value) => setState(() => _filter = value),
              ),
              const SizedBox(height: 12),
              // Tracking counts active students only; archived ones appear
              // in their own section below, from the same pages already read
              // — no extra Firestore read for them.
              if (state.students.isNotEmpty)
                TeacherTrackingSection(
                  students: state.students,
                  hasMoreStudents: state.hasMore,
                  onOpenStudent: _openProfile,
                ),
              if (noMatches)
                const TeacherNoStudentMatch()
              else ...[
                for (final student in activeMatches) ...[
                  _StudentDeviceCard(
                    student: student,
                    busy: _busyStudentId == student.id,
                    archiving: _archivingStudentId == student.id,
                    onReset: () => _reset(student),
                    onArchive: () => _archive(student),
                    onOpenProfile: () => _openProfile(student),
                  ),
                  const SizedBox(height: 12),
                ],
                if (archivedMatches.isNotEmpty) ...[
                  Text(
                    'طلاب مؤرشفون',
                    style: TeacherType.name.copyWith(color: palette.ink),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'دول برّه قائمتك والتقارير والحضور، بس بياناتهم وشغلهم محفوظين. استرجع أي طالب يرجع نشط زي ما كان.',
                    style: TeacherType.body.copyWith(color: palette.locked),
                  ),
                  const SizedBox(height: 12),
                  for (final student in archivedMatches) ...[
                    _ArchivedStudentCard(
                      student: student,
                      restoring: _restoringStudentId == student.id,
                      onRestore: () => _restore(student),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ],
              if (state.hasMore) ...[
                OutlinedButton.icon(
                  key: const Key('load-more-device-students'),
                  onPressed: state.loadingMore
                      ? null
                      : () => ref
                            .read(teacherStudentPagesProvider.notifier)
                            .loadMore(),
                  icon: const Icon(Icons.expand_more_rounded),
                  label: Text(
                    state.loadingMore
                        ? 'جارٍ تحميل بقية الطلاب...'
                        : 'عرض المزيد من الطلاب',
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  void _openProfile(ParentReportStudent student) {
    try {
      context.push('/teacher/students/${student.id}/profile');
    } on GoError {
      // Mounted without a router (tests and previews).
      return;
    }
  }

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

  /// Restoring mirrors the administrator restoring an archived teacher:
  /// confirm first, then the student comes back exactly as they were.
  Future<void> _restore(ParentReportStudent student) async {
    final teacher = ref.read(authControllerProvider);
    if (teacher == null) {
      showAppMessage(context, 'سجّل الدخول من جديد.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('استرجاع «${student.name}»؟'),
        content: const Text(
          'الطالب هيرجع نشط زي ما كان، وهيظهر تاني في قائمتك والتقارير والحضور. '
          'بياناته واشتراكه وكوده زي ما هم، مفيش حاجة هتتغير.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const Key('confirm-restore-student'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('استرجع الطالب'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _restoringStudentId = student.id);
    try {
      await ref
          .read(deviceBindingServiceProvider)
          .restore(studentId: student.id, teacherUid: teacher.id);
      if (!mounted) return;
      showAppMessage(context, 'رجع ${student.name} نشط زي ما كان.');
      ref.invalidate(teacherStudentPagesProvider);
    } on AppFailure catch (failure) {
      if (mounted) showAppMessage(context, failure.message);
    } finally {
      if (mounted) setState(() => _restoringStudentId = null);
    }
  }

  Future<void> _reset(ParentReportStudent student) async {
    final teacher = ref.read(authControllerProvider);
    if (teacher == null) {
      showAppMessage(context, 'سجّل الدخول من جديد.');
      return;
    }
    setState(() => _busyStudentId = student.id);
    try {
      await ref
          .read(deviceBindingServiceProvider)
          .reset(studentId: student.id, teacherUid: teacher.id);
      if (!mounted) return;
      showAppMessage(
        context,
        'تم تصفير جهاز ${student.name}. يدخل من موبايله الجديد مرة واحدة.',
      );
      ref.invalidate(teacherStudentPagesProvider);
    } on AppFailure catch (failure) {
      if (mounted) showAppMessage(context, failure.message);
    } finally {
      if (mounted) setState(() => _busyStudentId = null);
    }
  }
}

/// An active student: the light-board row, then the actions this page has
/// always had — profile, device reset, and the code-binding state.
class _StudentDeviceCard extends StatelessWidget {
  const _StudentDeviceCard({
    required this.student,
    required this.busy,
    required this.archiving,
    required this.onReset,
    required this.onArchive,
    required this.onOpenProfile,
  });

  final ParentReportStudent student;
  final bool busy;
  final bool archiving;
  final VoidCallback onReset;
  final VoidCallback onArchive;
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final palette = TeacherPalette.of(context);
    final bound = student.deviceBound;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TeacherStudentRow(
          student: student,
          deleting: archiving,
          onTap: onOpenProfile,
          // A teacher never deletes a student: the trash archives the
          // record and everything the student did stays.
          onDelete: onArchive,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                key: Key('student-profile-${student.id}'),
                onPressed: onOpenProfile,
                icon: const Icon(Icons.badge_outlined, size: 20),
                label: const Text('ملف الطالب'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(64, 48),
                  backgroundColor: palette.blue.withValues(alpha: 0.13),
                  foregroundColor: palette.blue,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            if (bound) ...[
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  key: Key('reset-device-${student.id}'),
                  onPressed: busy ? null : onReset,
                  icon: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.restart_alt_rounded, size: 20),
                  label: Text(busy ? 'جارٍ التصفير...' : 'تصفير الجهاز'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(64, 48),
                    foregroundColor: palette.ink,
                    backgroundColor: palette.inset,
                    side: BorderSide(color: palette.hairline),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Text(
          bound
              ? 'الكود متسجل على موبايل الطالب.'
              : 'الكود لسه متسجلش على أي موبايل.',
          style: TeacherType.small.copyWith(color: palette.locked),
        ),
      ],
    );
  }
}

/// One archived student: who they are, that nothing was lost, and the way
/// back.
class _ArchivedStudentCard extends StatelessWidget {
  const _ArchivedStudentCard({
    required this.student,
    required this.restoring,
    required this.onRestore,
  });

  final ParentReportStudent student;
  final bool restoring;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final palette = TeacherPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TeacherStudentRow(student: student),
        const SizedBox(height: 8),
        Text(
          'بياناته وشغله واشتراكه وكوده محفوظين زي ما هم.',
          style: TeacherType.small.copyWith(color: palette.locked),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          key: Key('restore-student-${student.id}'),
          onPressed: restoring ? null : onRestore,
          icon: restoring
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.unarchive_outlined, size: 20),
          label: Text(restoring ? 'جارٍ الاسترجاع...' : 'استرجاع الطالب'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(64, 48),
            backgroundColor: palette.success.withValues(alpha: 0.14),
            foregroundColor: palette.success,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ],
    );
  }
}

class _EmptyStudents extends StatelessWidget {
  const _EmptyStudents();

  @override
  Widget build(BuildContext context) {
    final palette = TeacherPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.groups_outlined, size: 46, color: palette.locked),
            const SizedBox(height: 12),
            Text(
              'مفيش طلاب على حسابك لسه.',
              style: TeacherType.name.copyWith(color: palette.ink),
            ),
          ],
        ),
      ),
    );
  }
}
