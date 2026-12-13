import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/auth_provider.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/grading_submission.dart';
import '../../../../shared/models/parent_report.dart';
import '../../../grading/presentation/providers/grading_providers.dart';
import '../providers/parent_reports_providers.dart';

/// Sends a parent their student's grades on WhatsApp.
///
/// The message is built from the submissions this teacher has already looked
/// at, so the button never needs a new query of its own. When the stored parent
/// number is missing or unusable the button stays disabled and says why,
/// instead of opening a chat with the wrong person.
class ParentReportsPage extends ConsumerWidget {
  const ParentReportsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final students = ref.watch(teacherStudentPagesProvider);
    final submissions =
        ref.watch(gradingQueueProvider).asData?.value ??
        const <GradingSubmission>[];

    return RoleDashboard(
      role: UserRole.teacher,
      child: students.when(
        loading: () => const LoadingView(),
        error: (error, stackTrace) => ErrorView(
          message: error is AppFailure
              ? error.message
              : 'تعذر تحميل الطلاب.',
          onRetry: () => ref.invalidate(teacherStudentPagesProvider),
        ),
        data: (state) => state.students.isEmpty
            ? const _EmptyReports()
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                children: [
                  const Text(
                    'تقارير أولياء الأمور',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'اضغط واتساب لإرسال تقرير درجات الطالب إلى ولي الأمر.',
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 12),
                  for (final student in state.students)
                    _StudentReportCard(
                      student: student,
                      results: _resultsFor(submissions, student.id),
                    ),
                  if (state.hasMore) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      key: const Key('load-more-students'),
                      onPressed: state.loadingMore
                          ? null
                          : () => ref
                                .read(teacherStudentPagesProvider.notifier)
                                .loadMore(),
                      icon: state.loadingMore
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.expand_more_rounded),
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

  /// The student's assessments, newest first, so the report reads like a
  /// timeline of what the teacher has graded.
  List<GradingSubmission> _resultsFor(
    List<GradingSubmission> submissions,
    String studentId,
  ) {
    final results = submissions
        .where(
          (submission) =>
              submission.studentId == studentId && !submission.isPractice,
        )
        .toList();
    results.sort((left, right) {
      final leftDate = left.submittedAt;
      final rightDate = right.submittedAt;
      if (leftDate == null && rightDate == null) return 0;
      if (leftDate == null) return 1;
      if (rightDate == null) return -1;
      return rightDate.compareTo(leftDate);
    });
    return results;
  }
}

class _StudentReportCard extends ConsumerStatefulWidget {
  const _StudentReportCard({required this.student, required this.results});

  final ParentReportStudent student;
  final List<GradingSubmission> results;

  @override
  ConsumerState<_StudentReportCard> createState() => _StudentReportCardState();
}

class _StudentReportCardState extends ConsumerState<_StudentReportCard> {
  bool _opening = false;

  Future<void> _send() async {
    final number = widget.student.whatsappNumber;
    if (number == null || _opening) return;
    final report = ParentReport(
      studentName: widget.student.name,
      grade: widget.student.grade,
      results: widget.results,
      // The teacher signs the report themselves, so the parent knows who wrote.
      teacherName: ref.read(authControllerProvider)?.name,
    );
    setState(() => _opening = true);
    try {
      final opened = await ref.read(externalLauncherProvider)(
        report.whatsappUri(number),
      );
      if (!mounted) return;
      if (!opened) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر فتح واتساب على هذا الجهاز.')),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final number = widget.student.whatsappNumber;
    final reason = _phoneProblem();
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(child: Icon(Icons.person_rounded)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.student.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'الصف ${widget.student.grade}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  key: Key('whatsapp-${widget.student.id}'),
                  onPressed: number == null || _opening ? null : _send,
                  icon: const Icon(Icons.chat_outlined, size: 18),
                  label: const Text('واتساب'),
                ),
              ],
            ),
            if (reason != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: Color(0xFFE49828),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      reason,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFE49828),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Why the button is disabled, in the words a teacher can act on.
  String? _phoneProblem() {
    final raw = widget.student.parentPhone.trim();
    if (raw.isEmpty) {
      return 'لا يمكن إرسال التقرير: رقم ولي الأمر غير مسجل.';
    }
    if (widget.student.whatsappNumber == null) {
      return 'لا يمكن إرسال التقرير: رقم ولي الأمر غير صحيح ($raw).';
    }
    return null;
  }
}

class _EmptyReports extends StatelessWidget {
  const _EmptyReports();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.groups_outlined,
            size: 44,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 10),
          const Text(
            'لا يوجد طلاب لديك بعد',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'سيظهر هنا طلابك لإرسال تقارير درجاتهم إلى أولياء الأمور.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ],
      ),
    ),
  );
}
