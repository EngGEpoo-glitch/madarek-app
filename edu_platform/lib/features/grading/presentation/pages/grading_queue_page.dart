import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/borhan_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/grading_submission.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../../../../shared/utils/score_label.dart';
import '../providers/grading_providers.dart';
import '../../../../shared/utils/date_label.dart';

/// What the teacher opens to grade: every submission handed to them, the ones
/// still waiting at the top, so a handed-in exam is never left ungraded by
/// accident.
class GradingQueuePage extends ConsumerWidget {
  const GradingQueuePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final submissions = ref.watch(gradingQueueProvider);
    return RoleDashboard(
      role: UserRole.teacher,
      child: submissions.when(
        loading: () => const LoadingView(),
        error: (error, stackTrace) => ErrorView(
          message: error is AppFailure
              ? error.message
              : 'تعذر تحميل التسليمات.',
          onRetry: () => ref.invalidate(gradingQueueProvider),
        ),
        data: (state) {
          final items = state.submissions;
          if (items.isEmpty) return const _EmptyGradingQueue();
          final pending = items.where((item) => !item.isGraded).toList();
          final graded = items.where((item) => item.isGraded).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            children: [
              Text(
                'قيد التصحيح (${pending.length})',
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              // The numbers count what is loaded. While older hand-ins are
              // still unread the screen says so instead of implying the queue
              // is empty.
              if (state.hasMore)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'فيه تسليمات أقدم لسه ما اتحمّلتش.',
                    style: TextStyle(color: BorhanColors.of(context).muted),
                  ),
                ),
              const SizedBox(height: 8),
              if (pending.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'لا توجد تسليمات بانتظار التصحيح.',
                    style: TextStyle(color: BorhanColors.of(context).muted),
                  ),
                ),
              for (final submission in pending)
                _SubmissionTile(submission: submission),
              if (graded.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Text(
                  'تم تصحيحها',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                for (final submission in graded)
                  _SubmissionTile(submission: submission),
              ],
              if (state.hasMore) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('load-more-submissions'),
                  onPressed: state.loadingMore
                      ? null
                      : () => ref
                            .read(gradingQueueProvider.notifier)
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
                        ? 'جارٍ تحميل بقية التسليمات...'
                        : 'عرض المزيد من التسليمات',
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _SubmissionTile extends StatelessWidget {
  const _SubmissionTile({required this.submission});

  final GradingSubmission submission;

  @override
  Widget build(BuildContext context) {
    final pending = !submission.isGraded;
    final tokens = BorhanColors.of(context);
    // The icon can carry the gold; the words next to it cannot (2.2:1).
    final tint = pending ? tokens.gold : tokens.success;
    final tintText = pending ? tokens.goldText : tokens.success;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.push('/teacher/grading/${submission.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: tint.withValues(alpha: 0.12),
                child: Icon(
                  pending
                      ? Icons.rate_review_outlined
                      : Icons.check_circle_outline,
                  color: tint,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      submission.studentName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      submission.quizTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: BorhanColors.of(context).muted),
                    ),
                    const SizedBox(height: 6),
                    _TypeChip(type: submission.type),
                    const SizedBox(height: 4),
                    Text(
                      formatDateTimeAr(submission.submittedAt),
                      style: TextStyle(
                        fontSize: 11,
                        color: BorhanColors.of(context).faint,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    pending
                        ? 'قيد التصحيح'
                        : scoreLabel(
                            submission.score!,
                            submission.totalScore,
                          ),
                    style: TextStyle(fontWeight: FontWeight.w800, color: tintText),
                  ),
                  if (pending)
                    Text(
                      'من ${submission.totalScore} درجة',
                      style: TextStyle(
                        fontSize: 11,
                        color: BorhanColors.of(context).faint,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The assessment kind as a small chip, so "امتحان" never runs into the date.
class _TypeChip extends StatelessWidget {
  const _TypeChip({required this.type});

  final QuizType type;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        type.label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _EmptyGradingQueue extends StatelessWidget {
  const _EmptyGradingQueue();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.fact_check_outlined,
            size: 44,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 10),
          const Text(
            'لا توجد تسليمات بعد',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'ستظهر هنا إجابات طلابك على الامتحانات والواجبات بمجرد تسليمها.',
            textAlign: TextAlign.center,
            style: TextStyle(color: BorhanColors.of(context).muted),
          ),
        ],
      ),
    ),
  );
}
