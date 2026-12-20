import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/failures.dart';
import '../../../core/theme/borhan_theme.dart';
import '../../../core/widgets/app_message.dart';
import '../domain/attendance.dart';
import 'attendance_providers.dart';

/// The attendance form a student fills after finishing a lecture 100%:
/// name, grade, center name — then they are recorded present (حاضر).
/// Shown only at the finish line; [AttendanceFormButton] enforces that.
Future<bool> showAttendanceForm(
  BuildContext context, {
  required String lectureId,
  String initialName = '',
  int? initialGrade,
}) async {
  final recorded = await showDialog<bool>(
    context: context,
    builder: (context) => _AttendanceFormDialog(
      lectureId: lectureId,
      initialName: initialName,
      initialGrade: initialGrade,
    ),
  );
  return recorded ?? false;
}

/// Entry point under the video: before 100% it explains the line instead
/// of offering the form; at 100% it opens the form, and once recorded it
/// says so.
class AttendanceFormButton extends ConsumerWidget {
  const AttendanceFormButton({
    super.key,
    required this.lectureId,
    required this.watchedPercent,
    this.initialName = '',
    this.initialGrade,
  });

  final String lectureId;
  final double watchedPercent;
  final String initialName;
  final int? initialGrade;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = BorhanColors.of(context);
    if (!canRecordAttendance(watchedPercent)) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_outline_rounded, size: 18, color: colors.muted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'تسجيل الحضور بيفتح بعد ما تخلص المحاضرة 100٪',
                style: BorhanType.secondary.copyWith(color: colors.muted),
              ),
            ),
          ],
        ),
      );
    }

    final mine = ref.watch(myAttendanceProvider(lectureId));
    final recorded = mine.asData?.value;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: OutlinedButton.icon(
        key: const Key('record-attendance'),
        onPressed: () async {
          final done = await showAttendanceForm(
            context,
            lectureId: lectureId,
            initialName: recorded?.studentName ?? initialName,
            initialGrade: recorded?.grade ?? initialGrade,
          );
          if (done) ref.invalidate(myAttendanceProvider(lectureId));
        },
        icon: Icon(
          recorded == null
              ? Icons.how_to_reg_outlined
              : Icons.check_circle_rounded,
          color: recorded == null ? colors.goldDeep : colors.success,
        ),
        label: Text(
          recorded == null
              ? 'سجّل حضورك'
              : 'حضورك متسجل في ${recorded.centerName} — دوس للتعديل',
        ),
      ),
    );
  }
}

class _AttendanceFormDialog extends ConsumerStatefulWidget {
  const _AttendanceFormDialog({
    required this.lectureId,
    required this.initialName,
    required this.initialGrade,
  });

  final String lectureId;
  final String initialName;
  final int? initialGrade;

  @override
  ConsumerState<_AttendanceFormDialog> createState() =>
      _AttendanceFormDialogState();
}

class _AttendanceFormDialogState extends ConsumerState<_AttendanceFormDialog> {
  late final _nameController = TextEditingController(text: widget.initialName);
  final _centerController = TextEditingController();
  late int? _grade = widget.initialGrade;
  bool _isSaving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _centerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تسجيل الحضور'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'خلصت المحاضرة 100٪، أحسنت. اكتب بياناتك عشان تتسجل حاضر عند مدرسك.',
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('attendance-name'),
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'الاسم',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                key: const Key('attendance-grade'),
                initialValue: _grade,
                decoration: const InputDecoration(
                  labelText: 'الصف',
                  prefixIcon: Icon(Icons.school_outlined),
                ),
                items: [
                  for (var grade = 1; grade <= 12; grade++)
                    DropdownMenuItem(value: grade, child: Text('الصف $grade')),
                ],
                onChanged: (value) => setState(() => _grade = value),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('attendance-center'),
                controller: _centerController,
                decoration: const InputDecoration(
                  labelText: 'اسم السنتر',
                  prefixIcon: Icon(Icons.storefront_outlined),
                ),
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
          key: const Key('submit-attendance'),
          onPressed: _isSaving ? null : _submit,
          child: Text(_isSaving ? 'جارٍ التسجيل...' : 'سجّلني حاضر'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    final error = attendanceFormError(
      name: _nameController.text,
      grade: _grade,
      centerName: _centerController.text,
    );
    if (error != null) {
      showAppMessage(context, error);
      return;
    }
    setState(() => _isSaving = true);
    try {
      await ref
          .read(attendanceRepositoryProvider)
          .recordAttendance(
            lectureId: widget.lectureId,
            studentName: _nameController.text,
            grade: _grade!,
            centerName: _centerController.text,
          );
      if (mounted) {
        showAppMessage(context, 'اتسجلت حاضر. بالتوفيق!');
        Navigator.pop(context, true);
      }
    } on AppFailure catch (failure) {
      if (mounted) showAppMessage(context, failure.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}
