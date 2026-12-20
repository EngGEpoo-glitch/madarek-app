import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/theme/borhan_theme.dart';
import '../../../../core/widgets/app_message.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../domain/models/admin_teacher_students.dart';
import '../../domain/renewal_month.dart';
import '../../domain/student_export.dart';
import '../providers/admin_providers.dart';
import '../providers/admin_teachers_providers.dart';

/// «المدرسين» — every teacher with their students, for the admin only.
///
/// No quizzes and no grades appear here by design: the admin manages who
/// is subscribed and until when; scores stay with the teacher. The route
/// guard keeps non-admins out of /admin/*, and the Firestore rules refuse
/// the underlying reads/writes to everyone but the admin.
class AdminTeachersPage extends ConsumerWidget {
  const AdminTeachersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final teachers = ref.watch(adminTeachersProvider);
    return RoleDashboard(
      role: UserRole.admin,
      child: teachers.when(
        loading: () => const LoadingView(),
        error: (error, stackTrace) => ErrorView(
          message: error is AppFailure
              ? error.message
              : 'تعذر تحميل قائمة المدرسين.',
          onRetry: () => ref.invalidate(adminTeachersProvider),
        ),
        data: (items) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'المدرسين',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(
              'كل مدرس بطلابه وتاريخ انتهاء أكوادهم، والتجديد والتصدير من هنا.',
              style: TextStyle(
                color: BorhanColors.of(context).muted,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 14),
            _ExportMenuButton(
              label: 'تصدير كل الطلاب',
              onExport: (kind) => _export(
                context,
                ref,
                kind,
                () => ref
                    .read(adminTeachersRepositoryProvider)
                    .getAllStudentsForExport(),
              ),
            ),
            const SizedBox(height: 14),
            if (items.isEmpty)
              const _EmptyPanel(
                icon: Icons.school_outlined,
                title: 'لا يوجد مدرسون بعد',
                subtitle: 'أضف أول مدرس من تبويب المدرسون.',
              )
            else
              for (final teacher in items)
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: BorhanColors.of(context).blueSoft,
                      child: Text(
                        teacher.name.isEmpty
                            ? 'م'
                            : teacher.name.characters.first,
                        style: TextStyle(
                          color: BorhanColors.of(context).blue,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    title: Text(
                      teacher.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      [
                        if (teacher.subject.isNotEmpty) teacher.subject,
                        '${teacher.studentCount} طالب',
                        if (!teacher.isActive) 'غير نشط',
                      ].join(' • '),
                    ),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: () => context.push(
                      '/admin/teachers/${teacher.id}',
                      extra: teacher,
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// One teacher's students: data, code end date, monthly renewal (one or
/// all), adding a code into the teacher's package, and export.
class AdminTeacherStudentsPage extends ConsumerWidget {
  const AdminTeacherStudentsPage({
    super.key,
    required this.teacherId,
    this.teacher,
  });

  final String teacherId;
  final AdminTeacherSummary? teacher;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final students = ref.watch(adminTeacherStudentsProvider(teacherId));
    final colors = BorhanColors.of(context);
    return RoleDashboard(
      role: UserRole.admin,
      child: students.when(
        loading: () => const LoadingView(),
        error: (error, stackTrace) => ErrorView(
          message: error is AppFailure
              ? error.message
              : 'تعذر تحميل طلاب المدرس.',
          onRetry: () =>
              ref.invalidate(adminTeacherStudentsProvider(teacherId)),
        ),
        data: (items) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'رجوع للمدرسين',
                  onPressed: () => context.pop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                Expanded(
                  child: Text(
                    teacher?.name ?? 'طلاب المدرس',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
            Text(
              '${items.length} طالب'
              '${teacher?.subject.isNotEmpty == true ? ' • ${teacher!.subject}' : ''}',
              style: TextStyle(color: colors.muted, fontSize: 12),
            ),
            const SizedBox(height: 14),
            _WideButton.primary(
              label: 'تجديد شهر لكل الطلاب',
              icon: Icons.autorenew_rounded,
              onPressed: items.isEmpty
                  ? null
                  : () => _confirmRenewAll(context, ref, items),
            ),
            const SizedBox(height: 10),
            _WideButton.secondary(
              label: 'إضافة كود جديد لباقة المدرس',
              icon: Icons.vpn_key_rounded,
              onPressed: () => _addCode(context, ref),
            ),
            const SizedBox(height: 10),
            _ExportMenuButton(
              label: 'تصدير طلاب المدرس',
              onExport: (kind) => _export(
                context,
                ref,
                kind,
                () => ref
                    .read(adminTeachersRepositoryProvider)
                    .getTeacherStudentsForExport(teacherId),
              ),
            ),
            const SizedBox(height: 14),
            if (items.isEmpty)
              const _EmptyPanel(
                icon: Icons.groups_outlined,
                title: 'لا يوجد طلاب عند المدرس ده بعد',
                subtitle: 'أضف كودًا جديدًا وهيتسجل الطالب هنا بعد تفعيله.',
              )
            else
              for (final student in items)
                _StudentCard(
                  student: student,
                  onRenew: () => _renewOne(context, ref, student),
                ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmRenewAll(
    BuildContext context,
    WidgetRef ref,
    List<AdminStudentRow> students,
  ) async {
    final plan = planRenewal(students, DateTime.now());
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تجديد شهر لكل الطلاب؟'),
        content: Text(
          'هيتمدد ${plan.moves.length} طالب شهرًا: اللي اشتراكه لسه شغال '
          'هيزيد شهر فوق تاريخ انتهائه، واللي انتهى هيزيد شهر من النهاردة. '
          'محدش هيخرج من حسابه ومحدش هيحتاج كود جديد.'
          '${plan.skippedNotActive > 0 ? '\n${plan.skippedNotActive} طالب مؤرشف هيتساب زي ما هو.' : ''}'
          '${plan.skippedNoEndDate > 0 ? '\n${plan.skippedNoEndDate} طالب من غير تاريخ انتهاء هيتساب زي ما هو.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('تجديد الكل'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final outcome = await ref
          .read(adminTeachersRepositoryProvider)
          .renewAllStudents(teacherId);
      ref.invalidate(adminTeacherStudentsProvider(teacherId));
      if (context.mounted) {
        showAppMessage(context, 'اتجدد ${outcome.renewed} طالب شهرًا.');
      }
    } on AppFailure catch (error) {
      if (context.mounted) showAppMessage(context, error.message);
    }
  }

  Future<void> _renewOne(
    BuildContext context,
    WidgetRef ref,
    AdminStudentRow student,
  ) async {
    try {
      final outcome = await ref
          .read(adminTeachersRepositoryProvider)
          .renewStudent(student.id);
      ref.invalidate(adminTeacherStudentsProvider(teacherId));
      if (!context.mounted) return;
      showAppMessage(
        context,
        outcome.renewed > 0
            ? 'اتجدد اشتراك ${student.name} شهرًا.'
            : 'الطالب ده ما اتجددش: '
                  '${outcome.skippedNotActive > 0 ? 'حسابه مؤرشف.' : 'ما عندوش تاريخ انتهاء.'}',
      );
    } on AppFailure catch (error) {
      if (context.mounted) showAppMessage(context, error.message);
    }
  }

  Future<void> _addCode(BuildContext context, WidgetRef ref) async {
    try {
      // The code enters the teacher's package automatically. Only the very
      // first code (or a package change) needs the admin to pick one.
      var added = await _tryAddCode(ref, packageId: null);
      if (added == null) {
        if (!context.mounted) return;
        final packageId = await _pickPackage(context, ref);
        if (packageId == null || !context.mounted) return;
        added = await _tryAddCode(ref, packageId: packageId);
      }
      if (added == null || !context.mounted) return;
      final result = added;
      ref.invalidate(adminTeachersProvider);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('كود جديد جاهز'),
          content: Text(
            'الكود: ${result.code}\n'
            'دخل باقة «${result.packageName}» تلقائيًا، ولازم يتفعّل خلال ٧ أيام.',
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: result.code));
                if (dialogContext.mounted) {
                  showAppMessage(dialogContext, 'اتنسخ الكود.');
                }
              },
              child: const Text('نسخ الكود'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('تمام'),
            ),
          ],
        ),
      );
    } on AppFailure catch (error) {
      if (context.mounted) showAppMessage(context, error.message);
    }
  }

  Future<AddedTeacherCode?> _tryAddCode(
    WidgetRef ref, {
    required String? packageId,
  }) async {
    try {
      return await ref
          .read(adminTeachersRepositoryProvider)
          .addCodeForTeacher(teacherId, packageId: packageId);
    } on AppFailure catch (error) {
      // No package remembered yet: let the admin pick it once.
      if (packageId == null && error.message.contains('اختر باقة')) {
        return null;
      }
      rethrow;
    }
  }

  Future<String?> _pickPackage(BuildContext context, WidgetRef ref) async {
    final packages = await ref.read(packagesProvider.future);
    if (!context.mounted) return null;
    if (packages.isEmpty) {
      showAppMessage(context, 'لا توجد باقات بعد؛ أنشئ باقة الأول.');
      return null;
    }
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('باقة المدرس'),
        children: [
          for (final package in packages)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext, package.id),
              child: Text('${package.name} — ${package.durationDays} يوم'),
            ),
        ],
      ),
    );
  }
}

Future<void> _export(
  BuildContext context,
  WidgetRef ref,
  StudentExportKind kind,
  Future<List<ExportStudent>> Function() load,
) async {
  try {
    final students = await load();
    if (students.isEmpty) {
      if (context.mounted) showAppMessage(context, 'لا يوجد طلاب للتصدير.');
      return;
    }
    // Built on this device and shared only where the admin chooses in the
    // system share sheet; the app uploads the file nowhere.
    await ref
        .read(exportSharerProvider)
        .share(
          fileName: kind.fileName(DateTime.now()),
          bytes: kind.build(students),
          mimeType: kind.mimeType,
        );
  } on AppFailure catch (error) {
    if (context.mounted) showAppMessage(context, error.message);
  }
}

class _ExportMenuButton extends StatelessWidget {
  const _ExportMenuButton({required this.label, required this.onExport});

  final String label;
  final void Function(StudentExportKind kind) onExport;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<StudentExportKind>(
      onSelected: onExport,
      itemBuilder: (context) => [
        for (final kind in StudentExportKind.values)
          PopupMenuItem(value: kind, child: Text(kind.label)),
      ],
      child: _WideButton.secondary(
        label: label,
        icon: Icons.file_download_rounded,
        onPressed: null,
      ),
    );
  }
}

class _StudentCard extends StatelessWidget {
  const _StudentCard({required this.student, required this.onRenew});

  final AdminStudentRow student;
  final VoidCallback onRenew;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    final now = DateTime.now();
    final endsAt = student.subscriptionEndsAt;
    final ended = student.planEndedAt(now);
    final expiryLabel = endsAt == null
        ? 'من غير تاريخ انتهاء'
        : 'ينتهي ${_formatDate(endsAt)}${ended ? ' — منتهي' : ''}';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: colors.blueSoft,
              child: Text(
                student.name.isEmpty ? 'ط' : student.name.characters.first,
                style: TextStyle(
                  color: colors.blue,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    student.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      'الصف ${student.grade}',
                      if (student.parentPhone.isNotEmpty)
                        'ولي الأمر ${student.parentPhone}',
                      if (student.recoveryEmail.isNotEmpty)
                        student.recoveryEmail,
                      if (!student.isActive) 'مؤرشف',
                    ].join(' • '),
                    style: TextStyle(color: colors.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    expiryLabel,
                    style: TextStyle(
                      color: ended ? colors.danger : colors.success,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'تجديد شهر',
              onPressed: onRenew,
              icon: const Icon(Icons.autorenew_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatDate(DateTime value) {
  final y = value.year.toString().padLeft(4, '0');
  final m = value.month.toString().padLeft(2, '0');
  final d = value.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

class _EmptyPanel extends StatelessWidget {
  const _EmptyPanel({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(icon, size: 40, color: colors.muted),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

/// A full-width action button whose label shrinks instead of overflowing:
/// the shared AppButton row cannot flex, and these labels are long.
class _WideButton extends StatelessWidget {
  const _WideButton.primary({
    required this.label,
    required this.icon,
    required this.onPressed,
  }) : primary = true;

  const _WideButton.secondary({
    required this.label,
    required this.icon,
    required this.onPressed,
  }) : primary = false;

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 19),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
    if (onPressed == null) {
      // Display-only (the export menu owns the tap): same look, no
      // disabled-button dimming.
      return Container(
        height: 48,
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.control,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.controlBorder),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: colors.ink),
          child: IconTheme.merge(
            data: IconThemeData(color: colors.ink),
            child: child,
          ),
        ),
      );
    }
    return SizedBox(
      height: 48,
      width: double.infinity,
      child: primary
          ? FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: colors.gold,
                foregroundColor: colors.goldInk,
              ),
              child: child,
            )
          : OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                backgroundColor: colors.control,
                foregroundColor: colors.ink,
                side: BorderSide(color: colors.controlBorder),
              ),
              child: child,
            ),
    );
  }
}
