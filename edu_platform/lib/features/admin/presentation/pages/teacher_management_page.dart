import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_message.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/borhan_theme.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/app_password_field.dart';
import '../../domain/models/teacher_profile.dart';
import '../../domain/teacher_email_suggestion.dart';
import '../providers/admin_providers.dart';

class TeacherManagementPage extends ConsumerWidget {
  const TeacherManagementPage({super.key, this.limited = false});

  /// A limited admin adds and archives/restores teachers, but never edits
  /// one and never sees student counts: the rules refuse both, so the
  /// screen does not offer them.
  final bool limited;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final teachers = ref.watch(teacherPagesProvider);
    return teachers.when(
      loading: () => const LoadingView(),
      error: (error, stackTrace) => ErrorView(
        message: _errorMessage(error),
        onRetry: () => ref.invalidate(teacherPagesProvider),
      ),
      data: (state) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          AppButton.primary(
            label: 'إضافة مدرس',
            icon: Icons.person_add_alt_1_rounded,
            onPressed: () => _openTeacherForm(
              context,
              ref,
              existingEmails: {
                for (final t in state.teachers) t.email.toLowerCase(),
              },
            ),
          ),
          const SizedBox(height: 14),
          if (state.teachers.isEmpty)
            const _EmptyPanel(
              icon: Icons.school_outlined,
              title: 'لا يوجد مدرسون بعد',
              subtitle: 'أضف أول مدرس لبدء إدارة المنصة.',
            )
          else
            for (final teacher in state.teachers)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  leading: CircleAvatar(
                    backgroundColor: AppTheme.primaryTint,
                    child: Text(
                      teacher.name.isEmpty
                          ? 'م'
                          : teacher.name.characters.first,
                      style: const TextStyle(
                        color: AppTheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(
                          teacher.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (teacher.isArchived) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: BorhanColors.of(context).inset,
                            borderRadius: BorderRadius.circular(
                              BorhanRadius.pill,
                            ),
                          ),
                          child: Text(
                            'مؤرشف',
                            style: BorhanType.caption.copyWith(
                              color: BorhanColors.of(context).muted,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        teacher.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.right,
                      ),
                      Text(
                        limited
                            ? '${teacher.subject.isEmpty ? '' : '${teacher.subject} • '}الصفوف ${teacher.allowedGrades.join('، ')}'
                            : '${teacher.subject.isEmpty ? '' : '${teacher.subject} • '}${teacher.studentCount} طالب • الصفوف ${teacher.allowedGrades.join('، ')}',
                      ),
                    ],
                  ),
                  isThreeLine: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!limited)
                        IconButton(
                          tooltip: 'تعديل بيانات المدرس',
                          onPressed: () =>
                              _openTeacherForm(context, ref, teacher: teacher),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                      IconButton(
                        key: Key(
                          teacher.isArchived
                              ? 'restore-teacher-${teacher.id}'
                              : 'archive-teacher-${teacher.id}',
                        ),
                        tooltip: teacher.isArchived
                            ? 'استرجاع المدرس'
                            : 'أرشفة المدرس',
                        onPressed: () => _confirmArchive(context, ref, teacher),
                        icon: Icon(
                          teacher.isArchived
                              ? Icons.unarchive_outlined
                              : Icons.archive_outlined,
                          color: teacher.isArchived
                              ? BorhanColors.of(context).blue
                              : BorhanColors.of(context).muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          if (state.hasMore)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: OutlinedButton.icon(
                key: const Key('load-more-teachers'),
                onPressed: state.loadingMore
                    ? null
                    : () => ref.read(teacherPagesProvider.notifier).loadMore(),
                icon: state.loadingMore
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.expand_more_rounded),
                label: Text(
                  state.loadingMore
                      ? 'جارٍ تحميل بقية المدرسين...'
                      : 'عرض المزيد من المدرسين',
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openTeacherForm(
    BuildContext context,
    WidgetRef ref, {
    TeacherProfile? teacher,
    Set<String> existingEmails = const {},
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) =>
          _TeacherFormDialog(teacher: teacher, existingEmails: existingEmails),
    );
    if (saved == true) {
      ref.invalidate(teachersProvider);
      ref.invalidate(adminStatsProvider);
    }
  }

  static String _errorMessage(Object error) =>
      error is AppFailure ? error.message : 'تعذر تحميل بيانات المدرسين.';

  /// Archiving never deletes: the teacher, their students and their work
  /// stay, and restoring brings the teacher back exactly as they were.
  Future<void> _confirmArchive(
    BuildContext context,
    WidgetRef ref,
    TeacherProfile teacher,
  ) async {
    final archiving = !teacher.isArchived;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          archiving ? 'أرشفة «${teacher.name}»؟' : 'استرجاع «${teacher.name}»؟',
        ),
        content: Text(
          archiving
              ? 'المدرس هيتأرشف: مش هيظهر في اختيارات توليد الأكواد، بس حسابه وطلابه وشغله هيفضلوا موجودين، وتقدر تسترجعه في أي وقت. مفيش حاجة هتتمسح.'
              : 'المدرس هيرجع نشط زي ما كان، وهيظهر تاني في اختيارات توليد الأكواد.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const Key('confirm-archive-teacher'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(archiving ? 'أرشف المدرس' : 'استرجع المدرس'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref
          .read(adminRepositoryProvider)
          .setTeacherArchived(teacherId: teacher.id, archived: archiving);
      ref.invalidate(teacherPagesProvider);
      ref.invalidate(teachersProvider);
      if (context.mounted) {
        showAppMessage(
          context,
          archiving ? 'اتأرشف المدرس.' : 'رجع المدرس نشط.',
        );
      }
    } on AppFailure catch (failure) {
      if (context.mounted) showAppMessage(context, failure.message);
    }
  }
}

class _TeacherFormDialog extends ConsumerStatefulWidget {
  const _TeacherFormDialog({this.teacher, this.existingEmails = const {}});

  final TeacherProfile? teacher;

  /// Emails already taken, so a suggestion never collides with a teacher who
  /// is already on the platform.
  final Set<String> existingEmails;

  @override
  ConsumerState<_TeacherFormDialog> createState() => _TeacherFormDialogState();
}

class _TeacherFormDialogState extends ConsumerState<_TeacherFormDialog> {
  late final _nameController = TextEditingController(
    text: widget.teacher?.name ?? '',
  );
  late final _emailController = TextEditingController(
    text: widget.teacher?.email ?? '',
  );
  late final _phoneController = TextEditingController(
    text: widget.teacher?.phone ?? '',
  );
  late final _subjectController = TextEditingController(
    text: widget.teacher?.subject ?? '',
  );
  final _passwordController = TextEditingController();
  late final Set<int> _selectedGrades = {...?widget.teacher?.allowedGrades};
  bool _isSaving = false;

  /// True once the admin types an email by hand; suggestions stop overwriting
  /// it from then on, the way Google's suggestions behave.
  bool _emailEditedByHand = false;
  List<String> _emailSuggestions = const [];

  void _onNameChanged(String name) {
    if (widget.teacher != null) return;
    final suggestions = suggestTeacherEmails(
      name,
      takenEmails: widget.existingEmails,
    );
    setState(() {
      _emailSuggestions = suggestions;
      if (!_emailEditedByHand && suggestions.isNotEmpty) {
        _emailController.text = suggestions.first;
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _subjectController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.teacher == null ? 'إضافة مدرس' : 'تعديل بيانات مدرس'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                onChanged: _onNameChanged,
                decoration: const InputDecoration(labelText: 'اسم المدرس'),
              ),
              const SizedBox(height: 10),
              // The address a teacher signs in with is their Firebase account,
              // not this document. Editing it here would say "saved" while the
              // login stayed the old one, so it is shown and not edited.
              TextField(
                key: const Key('teacher-email'),
                controller: _emailController,
                readOnly: widget.teacher != null,
                enabled: widget.teacher == null,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                onChanged: (_) => _emailEditedByHand = true,
                decoration: InputDecoration(
                  labelText: 'البريد الإلكتروني',
                  helperText: widget.teacher == null
                      ? 'بنقترحه من اسم المدرس، وتقدر تعدّله براحتك.'
                      : 'إيميل الدخول مش بيتغير من هنا.',
                ),
              ),
              if (widget.teacher == null && _emailSuggestions.length > 1) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final suggestion in _emailSuggestions)
                      ActionChip(
                        label: Text(
                          suggestion,
                          textDirection: TextDirection.ltr,
                        ),
                        onPressed: () => setState(() {
                          _emailController.text = suggestion;
                          _emailEditedByHand = true;
                        }),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'رقم الهاتف'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _subjectController,
                decoration: const InputDecoration(
                  labelText: 'المادة اللي بيدرّسها',
                  helperText: 'بتظهر لطلابه تحت اسم الدرس، زي رياضيات.',
                ),
              ),
              if (widget.teacher == null) ...[
                const SizedBox(height: 10),
                AppPasswordField(
                  controller: _passwordController,
                  labelText: 'كلمة المرور الأولية',
                  helperText:
                      'أدخل 6 أحرف على الأقل، ثم شاركها مع المدرس بأمان.',
                ),
              ],
              const SizedBox(height: 16),
              const Text(
                'الصفوف المسموح بها',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (var grade = 1; grade <= 12; grade++)
                    FilterChip(
                      label: Text('$grade'),
                      selected: _selectedGrades.contains(grade),
                      onSelected: (selected) => setState(() {
                        if (selected) {
                          _selectedGrades.add(grade);
                        } else {
                          _selectedGrades.remove(grade);
                        }
                      }),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _save,
          child: Text(_isSaving ? 'جارٍ الحفظ...' : 'حفظ'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final phone = _phoneController.text.trim();
    final password = _passwordController.text;
    if (name.isEmpty ||
        !email.contains('@') ||
        phone.isEmpty ||
        _selectedGrades.isEmpty ||
        (widget.teacher == null && password.length < 6)) {
      _showMessage('أكمل البيانات واختر صفًا دراسيًا واحدًا على الأقل.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      await ref
          .read(adminRepositoryProvider)
          .saveTeacher(
            teacherId: widget.teacher?.id,
            name: name,
            email: email,
            phone: phone,
            allowedGrades: _selectedGrades.toList()..sort(),
            initialPassword: widget.teacher == null ? password : null,
            subject: _subjectController.text.trim(),
          );
      if (mounted) Navigator.pop(context, true);
    } on AppFailure catch (failure) {
      _showMessage(failure.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showMessage(String message) => showAppMessage(context, message);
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 38),
      child: Column(
        children: [
          Icon(icon, size: 40, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 10),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(color: BorhanColors.of(context).muted),
          ),
        ],
      ),
    );
  }
}
