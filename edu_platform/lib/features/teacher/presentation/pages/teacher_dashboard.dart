import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/lecture_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/borhan_theme.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/grading_submission.dart';
import '../../../../shared/models/lecture.dart';
import '../../../grading/presentation/providers/grading_providers.dart';
import '../../../../core/widgets/load_more_button.dart';

class TeacherDashboard extends ConsumerWidget {
  const TeacherDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lectures = ref.watch(lectureListProvider);
    final pending =
        ref.watch(gradingQueueProvider).asData?.value.submissions ??
        const <GradingSubmission>[];
    final pendingCount = pending
        .where((submission) => !submission.isGraded)
        .length;
    final lectureCount = lectures.asData?.value.items.length;

    return RoleDashboard(
      role: UserRole.teacher,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppTheme.primary,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'لوحة المدرس',
                    style: TextStyle(
                      color: AppTheme.accent,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'كل شغلك التعليمي في مكان واحد',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _HeroStat(
                          label: 'محاضراتك',
                          value: lectureCount?.toString() ?? '—',
                          icon: Icons.play_lesson_rounded,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _HeroStat(
                          label: 'بانتظار التصحيح',
                          value: '$pendingCount',
                          icon: Icons.fact_check_outlined,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: AppButton.primary(
              label: 'إنشاء محاضرة جديدة',
              icon: Icons.add_circle_outline_rounded,
              onPressed: () => context.push('/teacher/lectures/new'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: _TeacherAction(
                    icon: Icons.chat_outlined,
                    title: 'تقارير أولياء الأمور',
                    subtitle: 'متابعة وتقارير',
                    onTap: () => context.go('/teacher/reports'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _TeacherAction(
                    icon: Icons.emoji_events_outlined,
                    title: 'لوحة الشرف',
                    subtitle: 'تكريم المتفوقين',
                    onTap: () => context.go('/teacher/honor-roll'),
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
                    : 'تعذر تحميل المحاضرات.',
                onRetry: () => ref.invalidate(lectureListProvider),
              ),
              data: (page) => page.items.isEmpty
                  ? const _EmptyTeacherLectures()
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                      itemCount:
                          page.items.length + 1 + (page.hasMore ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'محاضراتي',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${page.items.length} محاضرة',
                                  style: BorhanType.secondary.copyWith(
                                    color: BorhanColors.of(context).muted,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                        if (index == page.items.length + 1) {
                          return LoadMoreButton(
                            onPressed: () => ref
                                .read(lectureListProvider.notifier)
                                .loadMore(),
                          );
                        }
                        final lecture = page.items[index - 1];
                        return _TeacherLectureCard(
                          lecture: lecture,
                          number: index,
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.accent, size: 22),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    height: 1.1,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TeacherAction extends StatelessWidget {
  const _TeacherAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(BorhanRadius.card),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: AppTheme.primaryTint,
                child: Icon(icon, color: AppTheme.primary, size: 21),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BorhanType.cardTitle.copyWith(
                  color: colors.ink,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: BorhanType.secondary.copyWith(color: colors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TeacherLectureCard extends StatelessWidget {
  const _TeacherLectureCard({required this.lecture, required this.number});

  final Lecture lecture;
  final int number;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => context.push('/lectures/${lecture.id}'),
        borderRadius: BorderRadius.circular(BorhanRadius.card),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppTheme.primaryTint,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.play_lesson_rounded,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'المحاضرة $number',
                      style: BorhanType.caption.copyWith(color: colors.muted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      lecture.title,
                      style: BorhanType.cardTitle.copyWith(color: colors.ink),
                    ),
                    const SizedBox(height: 3),
                    // A lecture with no grade is not "الصف 0": it says nothing.
                    if (lecture.grade > 0)
                      Text(
                        'الصف ${lecture.grade}',
                        style: BorhanType.secondary.copyWith(
                          color: colors.muted,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(Icons.chevron_left_rounded, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyTeacherLectures extends StatelessWidget {
  const _EmptyTeacherLectures();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: AppTheme.primaryTint,
            child: const Icon(
              Icons.menu_book_outlined,
              color: AppTheme.primary,
              size: 30,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'لم تضف أي محاضرات بعد',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
          ),
          const SizedBox(height: 5),
          Text(
            'أنشئ محاضرتك الأولى وأضف روابط موادها.',
            textAlign: TextAlign.center,
            style: TextStyle(color: BorhanColors.of(context).muted),
          ),
        ],
      ),
    ),
  );
}
