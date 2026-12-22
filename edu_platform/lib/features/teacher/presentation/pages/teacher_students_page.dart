import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/auth_provider.dart';
import '../../../../core/theme/borhan_theme.dart';
import '../../../../core/providers/repository_providers.dart';
import '../../../../core/widgets/app_message.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/parent_report.dart';
import '../../../reports/presentation/providers/parent_reports_providers.dart';
import '../../../attendance/presentation/teacher_attendance_section.dart';

/// The teacher's students and the phone each code is tied to.
///
/// A student keeps no password: their code is the credential, so the app ties
/// it to the first phone that uses it. This screen is the teacher's way out
/// when a student changes or loses a phone. Clearing the binding lets the
/// student bind one new phone on their next sign-in, and nothing else about the
/// student changes.
class TeacherStudentsPage extends ConsumerStatefulWidget {
  const TeacherStudentsPage({super.key});

  @override
  ConsumerState<TeacherStudentsPage> createState() =>
      _TeacherStudentsPageState();
}

class _TeacherStudentsPageState extends ConsumerState<TeacherStudentsPage> {
  String? _busyStudentId;
  String? _archivingStudentId;
  String? _restoringStudentId;

  @override
  Widget build(BuildContext context) {
    final students = ref.watch(teacherStudentPagesProvider);

    return RoleDashboard(
      role: UserRole.teacher,
      child: students.when(
        loading: () => const LoadingView(),
        error: (error, stackTrace) => ErrorView(
          message: error is AppFailure ? error.message : 'تعذر تحميل الطلاب.',
          onRetry: () => ref.invalidate(teacherStudentPagesProvider),
        ),
        data: (state) =>
            state.students.isEmpty && state.archivedStudents.isEmpty
            ? const _EmptyStudents()
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                children: [
                  const Text(
                    'طلابي وأجهزتهم',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'كل كود مربوط بموبايل واحد. لو الطالب غيّر موبايله، صفّر الجهاز من هنا ويدخل من الجديد.',
                    style: TextStyle(color: BorhanColors.of(context).muted),
                  ),
                  const SizedBox(height: 12),
                  // Attendance counts active students only; archived ones
                  // appear in their own section below, from the same pages
                  // already read — no extra Firestore read for them.
                  if (state.students.isNotEmpty)
                    TeacherAttendanceSection(students: state.students),
                  for (final student in state.students)
                    _StudentDeviceCard(
                      student: student,
                      busy: _busyStudentId == student.id,
                      archiving: _archivingStudentId == student.id,
                      onReset: () => _reset(student),
                      onArchive: () => _archive(student),
                      onOpenProfile: () {
                        try {
                          context.push(
                            '/teacher/students/${student.id}/profile',
                          );
                        } on GoError {
                          // Mounted without a router (tests and previews).
                          return;
                        }
                      },
                    ),
                  if (state.archivedStudents.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const Text(
                      'طلاب مؤرشفون',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'دول برّه قائمتك والتقارير والحضور، بس بياناتهم وشغلهم محفوظين. استرجع أي طالب يرجع نشط زي ما كان.',
                      style: TextStyle(color: BorhanColors.of(context).muted),
                    ),
                    const SizedBox(height: 12),
                    for (final student in state.archivedStudents)
                      _ArchivedStudentCard(
                        student: student,
                        restoring: _restoringStudentId == student.id,
                        onRestore: () => _restore(student),
                      ),
                  ],
                  if (state.hasMore) ...[
                    const SizedBox(height: 8),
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
              ),
      ),
    );
  }

  Future<void> _archive(ParentReportStudent student) async {
    final teacher = ref.read(authControllerProvider);
    if (teacher == null) {
      showAppMessage(context, 'سجّل الدخول من جديد.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('أرشفة الطالب'),
        content: Text(
          '${student.name} هيتشال من قائمتك، وكل شغله محفوظ وممكن يترجع تاني. '
          'مفيش حاجة بتتمسح.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('أرشفة'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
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
    final bound = student.deviceBound;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: BorhanColors.of(context).blueSoft,
                  child: Icon(
                    bound
                        ? Icons.phone_android_rounded
                        : Icons.phone_iphone_rounded,
                    color: BorhanColors.of(context).blue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        student.name,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'الصف ${student.grade}',
                        style: TextStyle(color: BorhanColors.of(context).muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: Key('student-profile-${student.id}'),
              onPressed: onOpenProfile,
              icon: const Icon(Icons.badge_outlined),
              label: const Text('ملف الطالب'),
            ),
            const SizedBox(height: 10),
            Text(
              bound
                  ? 'الكود متسجل على موبايل الطالب.'
                  : 'الكود لسه متسجلش على أي موبايل.',
              style: TextStyle(
                color: BorhanColors.of(context).muted,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (bound) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: Key('reset-device-${student.id}'),
                onPressed: busy ? null : onReset,
                icon: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.restart_alt_rounded),
                label: Text(busy ? 'جارٍ التصفير...' : 'تصفير الجهاز'),
              ),
            ],
            const SizedBox(height: 8),
            // A teacher never deletes a student: the record is archived and
            // everything the student did stays.
            TextButton.icon(
              key: Key('archive-student-${student.id}'),
              onPressed: archiving ? null : onArchive,
              icon: archiving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.archive_outlined),
              label: Text(archiving ? 'جارٍ الأرشفة...' : 'أرشفة الطالب'),
            ),
          ],
        ),
      ),
    );
  }
}

/// One archived student: who they are, that nothing was lost, and the way
/// back. Colors come from [BorhanColors], so light and dark stay in sync.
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
    final colors = BorhanColors.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: colors.inset,
                  child: Icon(Icons.archive_outlined, color: colors.muted),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        student.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: colors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'الصف ${student.grade} • مؤرشف',
                        style: TextStyle(color: colors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'بياناته وشغله واشتراكه وكوده محفوظين زي ما هم.',
              style: TextStyle(
                color: colors.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: Key('restore-student-${student.id}'),
              onPressed: restoring ? null : onRestore,
              icon: restoring
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.unarchive_outlined),
              label: Text(restoring ? 'جارٍ الاسترجاع...' : 'استرجاع الطالب'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyStudents extends StatelessWidget {
  const _EmptyStudents();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.groups_outlined,
            size: 46,
            color: BorhanColors.of(context).faint,
          ),
          const SizedBox(height: 10),
          const Text(
            'مفيش طلاب على حسابك لسه.',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    ),
  );
}
