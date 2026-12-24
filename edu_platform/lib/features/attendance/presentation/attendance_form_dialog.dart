import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/failures.dart';
import '../../../core/theme/borhan_theme.dart';
import '../../../core/widgets/app_message.dart';
import '../../student/presentation/providers/student_providers.dart';
import '../domain/attendance.dart';
import 'attendance_providers.dart';

/// The attendance form a student confirms after really watching 90% of a
/// lecture: name and grade are filled automatically from the student's
/// app data and locked, only the center name is typed. Shown only past
/// the gate; [AttendanceFormButton] enforces that.
Future<bool> showAttendanceForm(
  BuildContext context, {
  required String lectureId,
  String initialName = '',
  int? initialGrade,
  String initialCenter = '',
  bool lockIdentity = false,
}) async {
  final recorded = await showDialog<bool>(
    context: context,
    builder: (context) => _AttendanceFormDialog(
      lectureId: lectureId,
      initialName: initialName,
      initialGrade: initialGrade,
      initialCenter: initialCenter,
      lockIdentity: lockIdentity,
    ),
  );
  return recorded ?? false;
}

/// Entry point under the video: before 90% really watched it explains the
/// line instead of offering the form; at 90% it opens the form with the
/// student's own name and grade already filled from their app data (the
/// profile the player already loaded for the watermark, so no extra
/// read), and once recorded it says so.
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
                'تسجيل الحضور بيفتح بعد مشاهدة 90٪ من المحاضرة فعليًا',
                style: BorhanType.secondary.copyWith(color: colors.muted),
              ),
            ),
          ],
        ),
      );
    }

    final mine = ref.watch(myAttendanceProvider(lectureId));
    final recorded = mine.asData?.value;
    // Name and grade from the student's own app data. An explicit
    // initial value (a preview, a test) wins; a recorded attendance
    // keeps what was recorded, center included.
    final student = ref.watch(currentStudentProvider).asData?.value;
    final name =
        recorded?.studentName ??
        (initialName.isNotEmpty ? initialName : (student?.name ?? ''));
    final grade = recorded?.grade ?? initialGrade ?? student?.grade;
    final lockIdentity = name.trim().length >= 3 && grade != null;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: OutlinedButton.icon(
        key: const Key('record-attendance'),
        onPressed: () async {
          final done = await showAttendanceForm(
            context,
            lectureId: lectureId,
            initialName: name,
            initialGrade: grade,
            initialCenter: recorded?.centerName ?? '',
            lockIdentity: lockIdentity,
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
    required this.initialCenter,
    required this.lockIdentity,
  });

  final String lectureId;
  final String initialName;
  final int? initialGrade;
  final String initialCenter;

  /// Name and grade came from the student's app data: shown locked, so
  /// the only thing left to write is the center. Without app data (a
  /// legacy account the profile could not load) the fields stay editable
  /// rather than blocking attendance entirely.
  final bool lockIdentity;

  @override
  ConsumerState<_AttendanceFormDialog> createState() =>
      _AttendanceFormDialogState();
}

class _AttendanceFormDialogState extends ConsumerState<_AttendanceFormDialog> {
  late final _nameController = TextEditingController(text: widget.initialName);
  late final _centerController = TextEditingController(
    text: widget.initialCenter,
  );
  late int? _grade = widget.initialGrade;
  late final _gradeController = TextEditingController(
    text: widget.initialGrade == null ? '' : 'الصف ${widget.initialGrade}',
  );
  bool _isSaving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _gradeController.dispose();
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
                'شاهدت 90٪ من المحاضرة فعليًا، أحسنت. اسمك وصفك '
                'متمليين من بياناتك، اكتب اسم السنتر بس عشان تتسجل '
                'حاضر عند مدرسك.',
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('attendance-name'),
                controller: _nameController,
                readOnly: widget.lockIdentity,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'الاسم',
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                  suffixIcon: widget.lockIdentity
                      ? const Icon(Icons.lock_outline_rounded, size: 18)
                      : null,
                ),
              ),
              const SizedBox(height: 10),
              if (widget.lockIdentity)
                TextField(
                  key: const Key('attendance-grade'),
                  readOnly: true,
                  controller: _gradeController,
                  decoration: const InputDecoration(
                    labelText: 'الصف',
                    prefixIcon: Icon(Icons.school_outlined),
                    suffixIcon: Icon(Icons.lock_outline_rounded, size: 18),
                  ),
                )
              else
                DropdownButtonFormField<int>(
                  key: const Key('attendance-grade'),
                  initialValue: _grade,
                  decoration: const InputDecoration(
                    labelText: 'الصف',
                    prefixIcon: Icon(Icons.school_outlined),
                  ),
                  items: [
                    for (var grade = 1; grade <= 12; grade++)
                      DropdownMenuItem(
                        value: grade,
                        child: Text('الصف $grade'),
                      ),
                  ],
                  onChanged: (value) => setState(() => _grade = value),
                ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('attendance-center'),
                controller: _centerController,
                autofocus: widget.lockIdentity,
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
