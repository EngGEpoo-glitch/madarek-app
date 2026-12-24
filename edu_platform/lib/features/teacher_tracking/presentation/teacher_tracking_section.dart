import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/failures.dart';
import '../../../core/providers/lecture_provider.dart';
import '../../../shared/models/lecture.dart';
import '../../../shared/models/lecture_quiz.dart';
import '../../../shared/models/parent_report.dart';
import '../../attendance/presentation/attendance_providers.dart';
import '../../teacher/presentation/widgets/teacher_light_widgets.dart';
import '../domain/lecture_tracking.dart';
import 'teacher_tracking_providers.dart';

enum _TrackingTab { quiz, homework, exam, attendance }

extension on _TrackingTab {
  String get label => switch (this) {
    _TrackingTab.quiz => 'كويز',
    _TrackingTab.homework => 'واجب',
    _TrackingTab.exam => 'امتحان',
    _TrackingTab.attendance => 'حضور',
  };

  QuizType? get quizType => switch (this) {
    _TrackingTab.quiz => QuizType.quiz,
    _TrackingTab.homework => QuizType.homework,
    _TrackingTab.exam => QuizType.exam,
    _TrackingTab.attendance => null,
  };
}

/// تقارير المدرس inside the «الطلاب» tab, as approved: pick a lecture,
/// switch كويز/واجب/امتحان/حضور, see سلّم/لسه/قفّل, filter and search,
/// tap a student to open their page. One lecture's quizzes and hand-ins
/// are read once; attendance is read only when its tab opens. Archived
/// students never appear, and a student who joined after the assessment
/// existed is not counted missing or absent.
class TeacherTrackingSection extends ConsumerStatefulWidget {
  const TeacherTrackingSection({
    super.key,
    required this.students,
    required this.onOpenStudent,
    this.hasMoreStudents = false,
  });

  /// The teacher's active students already loaded by the page. No phone
  /// or email is shown here — name and grade only.
  final List<ParentReportStudent> students;
  final ValueChanged<ParentReportStudent> onOpenStudent;

  /// The page still holds unloaded student pages; the numbers below then
  /// cover the loaded students only, and the section says so.
  final bool hasMoreStudents;

  @override
  ConsumerState<TeacherTrackingSection> createState() =>
      _TeacherTrackingSectionState();
}

class _TeacherTrackingSectionState
    extends ConsumerState<TeacherTrackingSection> {
  String? _lectureId;
  _TrackingTab _tab = _TrackingTab.quiz;
  TrackingFilter _filter = TrackingFilter.all;
  String _query = '';

  List<ParentReportStudent> _studentsFor(Lecture lecture) {
    final active = widget.students.where((s) => !s.isArchived);
    if (lecture.grade <= 0) return active.toList();
    return active.where((s) => s.grade == lecture.grade).toList();
  }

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
                Icon(Icons.fact_check_outlined, color: colors.gold),
                const SizedBox(width: 8),
                Text(
                  'تقارير المحاضرات',
                  style: TeacherType.name.copyWith(color: colors.ink),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'اختار محاضرة وشوف مين سلّم ومين لسه ومين قفّل الدرجة، وحضور كل محاضرة.',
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
                // Grade, then course order; the original order breaks
                // ties so lectures without a sequence keep their place.
                final indexed = items.indexed.toList()
                  ..sort((a, b) {
                    final grade = a.$2.grade.compareTo(b.$2.grade);
                    if (grade != 0) return grade;
                    final sequence = a.$2.sequence.compareTo(b.$2.sequence);
                    if (sequence != 0) return sequence;
                    return a.$1.compareTo(b.$1);
                  });
                final sorted = [for (final entry in indexed) entry.$2];
                final selected = sorted.firstWhere(
                  (lecture) => lecture.id == _lectureId,
                  orElse: () => sorted.first,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      key: const Key('tracking-lecture'),
                      initialValue: selected.id,
                      decoration: const InputDecoration(
                        labelText: 'المحاضرة',
                        prefixIcon: Icon(Icons.menu_book_outlined),
                      ),
                      items: [
                        for (final lecture in sorted)
                          DropdownMenuItem(
                            value: lecture.id,
                            child: Text(
                              lecture.grade > 0
                                  ? 'الصف ${lecture.grade} • ${lecture.title}'
                                  : lecture.title,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(() => _lectureId = value),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final tab in _TrackingTab.values)
                          ChoiceChip(
                            key: Key('tracking-tab-${tab.name}'),
                            label: Text(tab.label),
                            selected: _tab == tab,
                            onSelected: (_) => setState(() {
                              _tab = tab;
                              if (tab == _TrackingTab.attendance &&
                                  _filter == TrackingFilter.fullMarks) {
                                _filter = TrackingFilter.all;
                              }
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('tracking-search'),
                      decoration: const InputDecoration(
                        labelText: 'ابحث باسم الطالب',
                        prefixIcon: Icon(Icons.search_rounded),
                        isDense: true,
                      ),
                      onChanged: (value) => setState(() => _query = value),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final filter in TrackingFilter.values)
                          if (_tab != _TrackingTab.attendance ||
                              filter != TrackingFilter.fullMarks)
                            ChoiceChip(
                              key: Key('tracking-filter-${filter.name}'),
                              label: Text(
                                _tab == _TrackingTab.attendance &&
                                        filter == TrackingFilter.missing
                                    ? 'لسه ما حضرش'
                                    : filter.label,
                              ),
                              selected: _filter == filter,
                              onSelected: (_) =>
                                  setState(() => _filter = filter),
                            ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (widget.hasMoreStudents) ...[
                      Text(
                        'الأرقام دي على الطلاب المحمّلين في الصفحة؛ حمّل بقية الطلاب عشان تشمل الكل.',
                        style: TeacherType.small.copyWith(
                          color: colors.warning,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (_tab == _TrackingTab.attendance)
                      _AttendanceTab(
                        lecture: selected,
                        students: _studentsFor(selected),
                        filter: _filter,
                        query: _query,
                        onOpenStudent: widget.onOpenStudent,
                      )
                    else
                      _AssessmentTab(
                        lecture: selected,
                        type: _tab.quizType!,
                        students: _studentsFor(selected),
                        filter: _filter,
                        query: _query,
                        onOpenStudent: widget.onOpenStudent,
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

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.stats});

  final List<(String, int)> stats;

  @override
  Widget build(BuildContext context) {
    final colors = TeacherPalette.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (label, value) in stats)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: colors.inset,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '$label $value',
              style: TeacherType.body.copyWith(
                color: colors.ink,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
      ],
    );
  }
}

class _AssessmentTab extends ConsumerWidget {
  const _AssessmentTab({
    required this.lecture,
    required this.type,
    required this.students,
    required this.filter,
    required this.query,
    required this.onOpenStudent,
  });

  final Lecture lecture;
  final QuizType type;
  final List<ParentReportStudent> students;
  final TrackingFilter filter;
  final String query;
  final ValueChanged<ParentReportStudent> onOpenStudent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = TeacherPalette.of(context);
    final tracking = ref.watch(lectureTrackingProvider(lecture.id));
    return tracking.when(
      loading: () => const LinearProgressIndicator(),
      error: (error, stackTrace) => TextButton(
        onPressed: () => ref.invalidate(lectureTrackingProvider(lecture.id)),
        child: Text(
          error is AppFailure ? error.message : 'تعذر تحميل المتابعة.',
        ),
      ),
      data: (data) {
        final result = trackAssessment(
          students: students,
          assessment: data.assessmentOfType(type),
          submissions: data.submissions,
        );
        if (!result.hasAssessment) {
          return Text(
            'مفيش ${type.label} في المحاضرة دي.',
            key: Key('tracking-no-${type.value}'),
            style: TeacherType.body.copyWith(color: colors.locked),
          );
        }
        final rows = result.rows
            .where(
              (row) => trackingRowMatches(row, filter: filter, query: query),
            )
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StatsRow(
              stats: [
                ('سلّم', result.submittedCount),
                ('لسه', result.missingCount),
                ('قفّل الدرجة', result.fullMarksCount),
                if (result.joinedLateCount > 0)
                  ('انضم متأخر', result.joinedLateCount),
              ],
            ),
            const SizedBox(height: 8),
            if (rows.isEmpty)
              Text(
                'مفيش طالب مطابق للبحث أو الفلتر ده.',
                style: TeacherType.small.copyWith(color: colors.locked),
              )
            else
              for (final row in rows)
                _TrackingRowTile(
                  row: row,
                  totalScore: result.assessment!.totalScore,
                  onTap: () => onOpenStudent(row.student),
                ),
          ],
        );
      },
    );
  }
}

class _TrackingRowTile extends StatelessWidget {
  const _TrackingRowTile({
    required this.row,
    required this.totalScore,
    required this.onTap,
  });

  final StudentTrackingRow row;
  final int totalScore;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = TeacherPalette.of(context);
    final submission = row.submission;
    final (label, color) = switch (row.state) {
      TrackingState.fullMarks => ('قفّل الدرجة', colors.gold),
      TrackingState.submitted => (
        '${submission!.score} من ${submission.totalScore}',
        colors.success,
      ),
      TrackingState.ungraded => ('سلّم • قيد التصحيح', colors.warning),
      TrackingState.missing => ('لسه ما سلّمش', colors.locked),
      TrackingState.joinedLate => ('انضم بعد نزولها', colors.locked),
    };
    return InkWell(
      key: Key('tracking-student-${row.student.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
        child: Row(
          children: [
            Icon(
              row.isFullMarks
                  ? Icons.star_rounded
                  : row.hasSubmitted
                  ? Icons.check_circle_rounded
                  : Icons.hourglass_empty_rounded,
              size: 20,
              color: color,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.student.name,
                    style: TeacherType.body.copyWith(color: colors.ink),
                  ),
                  Text(
                    'الصف ${row.student.grade}',
                    style: TeacherType.small.copyWith(color: colors.locked),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                row.isFullMarks
                    ? '$label • ${submission!.score} من $totalScore'
                    : label,
                style: TeacherType.small.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AttendanceTab extends ConsumerWidget {
  const _AttendanceTab({
    required this.lecture,
    required this.students,
    required this.filter,
    required this.query,
    required this.onOpenStudent,
  });

  final Lecture lecture;
  final List<ParentReportStudent> students;
  final TrackingFilter filter;
  final String query;
  final ValueChanged<ParentReportStudent> onOpenStudent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = TeacherPalette.of(context);
    final attendance = ref.watch(lectureAttendanceProvider(lecture.id));
    return attendance.when(
      loading: () => const LinearProgressIndicator(),
      error: (error, stackTrace) => TextButton(
        onPressed: () => ref.invalidate(lectureAttendanceProvider(lecture.id)),
        child: Text(error is AppFailure ? error.message : 'تعذر تحميل الحضور.'),
      ),
      data: (records) {
        final result = trackAttendance(
          students: students,
          records: records,
          lectureCreatedAt: lecture.createdAt,
        );
        final rows = result.rows
            .where(
              (row) => attendanceRowMatches(row, filter: filter, query: query),
            )
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StatsRow(
              stats: [
                ('حضر', result.presentCount),
                ('لسه', result.absentCount),
                if (result.joinedLateCount > 0)
                  ('انضم متأخر', result.joinedLateCount),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'الطالب بيتسجل حاضر لما يخلص المحاضرة ويكتب بيانات الحضور.',
              style: TeacherType.small.copyWith(color: colors.locked),
            ),
            const SizedBox(height: 8),
            if (rows.isEmpty)
              Text(
                'مفيش طالب مطابق للبحث أو الفلتر ده.',
                style: TeacherType.small.copyWith(color: colors.locked),
              )
            else
              for (final row in rows)
                InkWell(
                  key: Key('tracking-student-${row.student.id}'),
                  onTap: () => onOpenStudent(row.student),
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 7,
                      horizontal: 4,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          row.isPresent
                              ? Icons.check_circle_rounded
                              : Icons.hourglass_empty_rounded,
                          size: 20,
                          color: row.isPresent ? colors.success : colors.locked,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                row.student.name,
                                style: TeacherType.body.copyWith(
                                  color: colors.ink,
                                ),
                              ),
                              Text(
                                row.isPresent
                                    ? 'الصف ${row.record!.grade} • ${row.record!.centerName}'
                                    : 'الصف ${row.student.grade}',
                                style: TeacherType.small.copyWith(
                                  color: colors.locked,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color:
                                (row.isPresent ? colors.success : colors.locked)
                                    .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            row.isPresent
                                ? 'حضر'
                                : row.joinedLate
                                ? 'انضم بعدها'
                                : 'لسه',
                            style: TeacherType.small.copyWith(
                              color: row.isPresent
                                  ? colors.success
                                  : colors.locked,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}
