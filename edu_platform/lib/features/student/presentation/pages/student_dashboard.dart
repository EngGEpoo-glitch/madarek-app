import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/borhan_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/lecture_content_provider.dart';
import '../../../../core/providers/lecture_provider.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/lecture.dart';
import '../../../../shared/models/lecture_progress.dart';
import '../providers/student_providers.dart';
import '../widgets/plan_banner.dart';
import '../widgets/xp_summary_card.dart';

class StudentDashboard extends ConsumerWidget {
  const StudentDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lectures = ref.watch(lecturesProvider);
    final student = ref.watch(currentStudentProvider);
    final progress = ref.watch(studentLectureProgressProvider);

    return RoleDashboard(
      role: UserRole.student,
      child: Column(
        children: [
          if (student.asData?.value.planEnded ?? false)
            PlanBanner(endsAt: student.asData?.value.subscriptionEndsAt),
          student.when(
            data: (profile) => Card(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person_rounded)),
                title: Text(
                  profile.name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  'رقم الطالب: ${profile.id} • الصف ${profile.grade}',
                ),
              ),
            ),
            loading: () => const Padding(
              padding: EdgeInsets.all(12),
              child: LinearProgressIndicator(),
            ),
            error: (error, stackTrace) => Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                error is AppFailure
                    ? error.message
                    : 'تعذر تحميل بيانات الطالب.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
          const XpSummaryCard(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => context.push('/student/results'),
                    icon: const Icon(Icons.emoji_events_outlined),
                    label: const Text('نتائجي ودرجاتي'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => context.push('/student/support'),
                    icon: const Icon(Icons.support_agent_rounded),
                    label: const Text('بلاغاتي'),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: lectures.when(
              loading: () => const LoadingView(),
              error: (error, stackTrace) => ErrorView(
                message: error is AppFailure
                    ? error.message
                    : 'تعذر تحميل المحاضرات. حاول مرة أخرى.',
                onRetry: () => ref.invalidate(lecturesProvider),
              ),
              data: (items) => progress.when(
                loading: () => const LoadingView(),
                error: (error, stackTrace) => ErrorView(
                  message: error is AppFailure
                      ? error.message
                      : 'تعذر تحميل تقدم المحاضرات.',
                  onRetry: () => ref.invalidate(studentLectureProgressProvider),
                ),
                data: (itemsProgress) => _StudentLectureList(
                  lectures: items,
                  progress: itemsProgress,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StudentLectureList extends StatelessWidget {
  const _StudentLectureList({required this.lectures, required this.progress});

  final List<Lecture> lectures;
  final Map<String, LectureProgress> progress;

  @override
  Widget build(BuildContext context) {
    if (lectures.isEmpty) {
      return const Center(child: Text('لا توجد محاضرات متاحة حاليًا.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      itemCount: lectures.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              'محاضراتك',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
          );
        }

        final lectureIndex = index - 1;
        final lecture = lectures[lectureIndex];
        final previousProgress = lectureIndex == 0
            ? null
            : progress[lectures[lectureIndex - 1].id];
        final isUnlocked =
            lectureIndex == 0 ||
            (previousProgress?.completed ?? false) ||
            (previousProgress?.watchedPercent ?? 0) >= 0.8;
        final ownProgress = progress[lecture.id];

        final colors = BorhanColors.of(context);
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            // A locked lecture is a state, not a disabled control: the card
            // stays legible and simply does nothing when tapped. Greyed-out
            // ListTile text is drawn at 38٪ of the ink, which on a white card
            // is about 2.4:1 — unreadable for the one line that explains why
            // the lecture will not open.
            onTap: isUnlocked
                ? () => context.push('/lectures/${lecture.id}')
                : null,
            leading: CircleAvatar(
              backgroundColor: isUnlocked
                  ? AppTheme.primaryTint
                  : colors.cardHigh,
              child: Icon(
                isUnlocked ? Icons.play_arrow_rounded : Icons.lock_rounded,
                color: isUnlocked ? AppTheme.primary : colors.muted,
              ),
            ),
            title: Text(
              lecture.title,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: colors.ink,
              ),
            ),
            subtitle: Text(
              isUnlocked
                  ? 'الصف ${lecture.grade} • ${ownProgress == null ? 'لم تبدأ بعد' : '${(ownProgress.watchedPercent * 100).round()}% مكتمل'}'
                  : 'مقفولة — أكمل 80٪ من المحاضرة السابقة',
              style: TextStyle(color: colors.muted),
            ),
            trailing: Icon(
              isUnlocked ? Icons.chevron_left_rounded : Icons.lock_outline_rounded,
              color: isUnlocked ? colors.ink : colors.muted,
            ),
          ),
        );
      },
    );
  }
}
