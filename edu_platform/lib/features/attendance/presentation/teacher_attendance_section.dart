import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/failures.dart';
import '../../../core/providers/lecture_provider.dart';
import '../../teacher/presentation/widgets/teacher_light_widgets.dart';
import '../../../shared/models/parent_report.dart';
import '../domain/attendance.dart';
import 'attendance_providers.dart';

/// The teacher's attendance view inside the «الطلاب» tab: pick a lecture,
/// see how many students recorded attendance (حضر) out of the class, and
/// each student's state — حضر with their center, or لسه.
class TeacherAttendanceSection extends ConsumerStatefulWidget {
  const TeacherAttendanceSection({super.key, required this.students});

  final List<ParentReportStudent> students;

  @override
  ConsumerState<TeacherAttendanceSection> createState() =>
      _TeacherAttendanceSectionState();
}

class _TeacherAttendanceSectionState
    extends ConsumerState<TeacherAttendanceSection> {
  String? _lectureId;

  @override
  Widget build(BuildContext context) {
    final colors = TeacherPalette.of(context);
    final lectures = ref.watch(lecturesProvider);

    return Card(
      color: colors.surface,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.how_to_reg_outlined, color: colors.gold),
                const SizedBox(width: 8),
                Text(
                  'حضور المحاضرات',
                  style: TeacherType.name.copyWith(color: colors.ink),
                ),
                const Spacer(),
                Text(
                  '${widget.students.length} طالب',
                  style: TeacherType.small.copyWith(color: colors.locked),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'الطالب بيتسجل حاضر لما يخلص المحاضرة 100٪ ويكتب اسمه وصفه واسم السنتر.',
              style: TeacherType.small.copyWith(color: colors.locked),
            ),
            const SizedBox(height: 12),
            lectures.when(
              loading: () => const LinearProgressIndicator(),
              error: (error, stackTrace) => TextButton(
                onPressed: () => ref.invalidate(lecturesProvider),
                child: Text(
                  error is AppFailure ? error.message : 'تعذر تحميل المحاضرات.',
                ),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return Text(
                    'لا توجد محاضرات بعد.',
                    style: TeacherType.small.copyWith(color: colors.locked),
                  );
                }
                final selected = items.any((l) => l.id == _lectureId)
                    ? _lectureId
                    : items.first.id;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      key: const Key('attendance-lecture'),
                      initialValue: selected,
                      decoration: const InputDecoration(
                        labelText: 'المحاضرة',
                        prefixIcon: Icon(Icons.menu_book_outlined),
                      ),
                      items: [
                        for (final lecture in items)
                          DropdownMenuItem(
                            value: lecture.id,
                            child: Text(lecture.title),
                          ),
                      ],
                      onChanged: (value) => setState(() => _lectureId = value),
                    ),
                    const SizedBox(height: 12),
                    _AttendanceList(
                      lectureId: selected!,
                      students: widget.students,
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _AttendanceList extends ConsumerWidget {
  const _AttendanceList({required this.lectureId, required this.students});

  final String lectureId;
  final List<ParentReportStudent> students;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = TeacherPalette.of(context);
    final attendance = ref.watch(lectureAttendanceProvider(lectureId));
    return attendance.when(
      loading: () => const LinearProgressIndicator(),
      error: (error, stackTrace) => TextButton(
        onPressed: () => ref.invalidate(lectureAttendanceProvider(lectureId)),
        child: Text(error is AppFailure ? error.message : 'تعذر تحميل الحضور.'),
      ),
      data: (records) {
        final present = students
            .where(
              (s) =>
                  attendanceStateFor(s.id, records) == AttendanceState.present,
            )
            .length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.check_circle_rounded, color: colors.success),
                const SizedBox(width: 6),
                Text(
                  'حضر $present من ${students.length}',
                  style: TeacherType.body.copyWith(
                    color: colors.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final student in students)
              _AttendanceRow(
                student: student,
                record: _recordFor(student.id, records),
              ),
          ],
        );
      },
    );
  }

  AttendanceRecord? _recordFor(
    String studentId,
    List<AttendanceRecord> records,
  ) {
    for (final record in records) {
      if (record.studentId == studentId) return record;
    }
    return null;
  }
}

class _AttendanceRow extends StatelessWidget {
  const _AttendanceRow({required this.student, required this.record});

  final ParentReportStudent student;
  final AttendanceRecord? record;

  @override
  Widget build(BuildContext context) {
    final colors = TeacherPalette.of(context);
    final present = record != null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(
            present
                ? Icons.check_circle_rounded
                : Icons.hourglass_empty_rounded,
            size: 20,
            color: present ? colors.success : colors.locked,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  student.name,
                  style: TeacherType.body.copyWith(color: colors.ink),
                ),
                Text(
                  present
                      ? 'الصف ${record!.grade} • ${record!.centerName}'
                      : 'الصف ${student.grade}',
                  style: TeacherType.small.copyWith(color: colors.locked),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: present
                  ? colors.success.withValues(alpha: 0.12)
                  : colors.inset,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              present ? 'حضر' : 'لسه',
              style: TeacherType.small.copyWith(
                color: present ? colors.success : colors.locked,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
