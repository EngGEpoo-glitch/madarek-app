import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/borhan_theme.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/grading_submission.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../../../../shared/utils/score_label.dart';
import '../../../exam/presentation/widgets/exam_exit_notice.dart';
import '../providers/grading_providers.dart';
import '../../../../shared/utils/date_label.dart';
import '../widgets/grading_labels.dart';
import '../../../lecture/presentation/widgets/question_image.dart';

/// One submission, question by question: the student's answer next to the
/// model answer, the automatic result, and a mark the teacher sets or overrides.
/// Saving the marks writes their total as the grade the student sees.
class GradeSubmissionPage extends ConsumerStatefulWidget {
  const GradeSubmissionPage({super.key, required this.submissionId});

  final String submissionId;

  @override
  ConsumerState<GradeSubmissionPage> createState() =>
      _GradeSubmissionPageState();
}

class _GradeSubmissionPageState extends ConsumerState<GradeSubmissionPage> {
  final Map<String, int> _marks = {};
  bool _initialized = false;
  bool _saving = false;

  /// Starts every question from the mark already stored, or from the automatic
  /// result when the teacher has not marked it yet.
  void _initializeMarks(GradingSubmission submission) {
    if (_initialized) return;
    _initialized = true;
    _marks.addAll(submission.draftMarks());
  }

  void _setMark(QuizQuestion question, int value) {
    final clamped = value.clamp(0, question.points);
    if (_marks[question.id] == clamped) return;
    setState(() => _marks[question.id] = clamped);
  }

  int _draftTotal(GradingSubmission submission) => submission.questions
      .fold<int>(0, (total, question) => total + (_marks[question.id] ?? 0));

  Future<void> _save(GradingSubmission submission) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(gradingRepositoryProvider)
          .saveGrades(
            submissionId: submission.id,
            questionScores: {
              for (final question in submission.questions)
                question.id: _marks[question.id] ?? 0,
            },
          );
      ref.invalidate(gradingQueueProvider);
      ref.invalidate(submissionToGradeProvider(widget.submissionId));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم حفظ الدرجات')));
      context.pop();
    } on AppFailure catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final submission = ref.watch(
      submissionToGradeProvider(widget.submissionId),
    );
    return RoleDashboard(
      role: UserRole.teacher,
      child: submission.when(
        loading: () => const LoadingView(),
        error: (error, stackTrace) => ErrorView(
          message: error is AppFailure
              ? error.message
              : 'تعذر تحميل هذا التسليم.',
          onRetry: () =>
              ref.invalidate(submissionToGradeProvider(widget.submissionId)),
        ),
        data: (data) {
          _initializeMarks(data);
          if (data.questions.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(28),
                child: Text(
                  'هذا الاختبار لا يحتوي على أسئلة، فلا يوجد ما يُصحح.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final total = _draftTotal(data);
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  children: [
                    _SubmissionHeader(submission: data),
                    ExamExitNotice(
                      studentId: data.studentId,
                      quizId: data.quizId,
                    ),
                    const SizedBox(height: 4),
                    for (var index = 0; index < data.questions.length; index++)
                      _QuestionCard(
                        index: index,
                        submission: data,
                        question: data.questions[index],
                        mark: _marks[data.questions[index].id] ?? 0,
                        onChanged: (value) =>
                            _setMark(data.questions[index], value),
                      ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    border: Border(
                      top: BorderSide(color: BorhanColors.of(context).hairline),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'المجموع',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const Spacer(),
                          Text(
                            scoreLabel(total, data.totalScore),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                              color: total == data.totalScore
                                  ? BorhanColors.of(context).success
                                  : BorhanColors.of(context).gold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      AppButton.primary(
                        label: _saving ? 'جارٍ الحفظ...' : 'حفظ الدرجات',
                        icon: Icons.save_outlined,
                        onPressed: _saving ? null : () => _save(data),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SubmissionHeader extends StatelessWidget {
  const _SubmissionHeader({required this.submission});

  final GradingSubmission submission;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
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
                        submission.studentName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        submission.quizTitle,
                        style: TextStyle(color: BorhanColors.of(context).muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary
                        .withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    submission.type.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'سُلّم في ${formatDateTimeAr(submission.submittedAt)}',
                    style: TextStyle(
                      fontSize: 11,
                      color: BorhanColors.of(context).faint,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              submission.isGraded
                  ? 'تم تصحيح هذا التسليم. تعديل الدرجات يحدّث درجة الطالب.'
                  : 'لم يُصحح بعد. الدرجة الكاملة ${submission.totalScore}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: submission.isGraded
                    ? BorhanColors.of(context).success
                    : BorhanColors.of(context).gold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.index,
    required this.submission,
    required this.question,
    required this.mark,
    required this.onChanged,
  });

  final int index;
  final GradingSubmission submission;
  final QuizQuestion question;
  final int mark;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final answer = submission.answerFor(question.id).trim();
    final auto = submission.autoPointsFor(question);
    final automatic = auto == question.points;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'السؤال ${index + 1}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  pointsLabel(question.points),
                  style: TextStyle(
                    fontSize: 12,
                    color: BorhanColors.of(context).faint,
                  ),
                ),
              ],
            ),
            if (question.text.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(question.text),
            ],
            if (question.hasImage) ...[
              const SizedBox(height: 10),
              QuestionImage(imageDriveId: question.imageDriveId),
            ],
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                // The answer sits on the theme's tint and uses the theme's ink:
                // the light-mode constant turned the box pale blue with
                // near-white text in dark mode.
                color: BorhanColors.of(context).blueSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'إجابة الطالب',
                    style: TextStyle(
                      fontSize: 11,
                      color: BorhanColors.of(context).muted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    answer.isEmpty ? 'لم يجب' : answer,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: answer.isEmpty
                          ? BorhanColors.of(context).faint
                          : null,
                    ),
                  ),
                ],
              ),
            ),
            if (question.correctAnswer.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'الإجابة النموذجية: ${question.correctAnswer}',
                style: TextStyle(
                  fontSize: 12,
                  color: BorhanColors.of(context).success,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              question.type == QuizQuestionType.multipleChoice
                  ? (automatic
                        ? 'التصحيح التلقائي: صحيحة'
                        : 'التصحيح التلقائي: خاطئة')
                  : (automatic
                        ? 'التصحيح التلقائي: مطابقة نصية'
                        : 'إجابة قصيرة — تحتاج إلى تصحيحك'),
              style: TextStyle(
                fontSize: 12,
                color: automatic
                    ? BorhanColors.of(context).success
                    : BorhanColors.of(context).gold,
              ),
            ),
            const Divider(height: 20),
            Row(
              children: [
                const Text(
                  'الدرجة',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                // Reading right to left, "increase" comes first and "decrease"
                // last, the way the rest of the screen reads.
                IconButton(
                  key: Key('mark-plus-${question.id}'),
                  tooltip: 'زيادة الدرجة',
                  onPressed: mark < question.points
                      ? () => onChanged(mark + 1)
                      : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
                Text(
                  scoreLabel(mark, question.points),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                IconButton(
                  key: Key('mark-minus-${question.id}'),
                  tooltip: 'إنقاص الدرجة',
                  onPressed: mark > 0 ? () => onChanged(mark - 1) : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
