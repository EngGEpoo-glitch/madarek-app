import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/borhan_theme.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/lecture_provider.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/grading_submission.dart';
import '../../../../shared/models/lecture.dart';
import '../../../grading/presentation/providers/grading_providers.dart';

class TeacherDashboard extends ConsumerWidget {
  const TeacherDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lectures = ref.watch(lecturesProvider);
    final pending =
        ref.watch(gradingQueueProvider).asData?.value.submissions ??
        const <GradingSubmission>[];
    final pendingCount = pending
        .where((submission) => !submission.isGraded)
        .length;
    return RoleDashboard(
      role: UserRole.teacher,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: AppButton.primary(
              label: 'إنشاء محاضرة جديدة',
              icon: Icons.add_circle_outline_rounded,
              onPressed: () => context.push('/teacher/lectures/new'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: AppButton.secondary(
              label: pendingCount == 0
                  ? 'تصحيح التسليمات'
                  : 'تصحيح التسليمات ($pendingCount)',
              icon: Icons.fact_check_outlined,
              onPressed: () => context.push('/teacher/grading'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: AppButton.secondary(
              label: 'أسئلة الطلاب',
              icon: Icons.question_answer_outlined,
              onPressed: () => context.push('/teacher/questions'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: AppButton.secondary(
              label: 'تقارير أولياء الأمور',
              icon: Icons.chat_outlined,
              onPressed: () => context.push('/teacher/reports'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: AppButton.secondary(
              label: 'طلابي وأجهزتهم',
              icon: Icons.phonelink_lock_rounded,
              onPressed: () => context.push('/teacher/students'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: AppButton.secondary(
              label: 'لوحة الشرف',
              icon: Icons.emoji_events_outlined,
              onPressed: () => context.push('/teacher/honor-roll'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: AppButton.secondary(
              label: 'بلاغات الدعم الفني',
              icon: Icons.support_agent_rounded,
              onPressed: () => context.push('/teacher/support'),
            ),
          ),
          Expanded(
            child: lectures.when(
              loading: () => const LoadingView(),
              error: (error, stackTrace) => ErrorView(
                message: error is AppFailure
                    ? error.message
                    : 'تعذر تحميل المحاضرات.',
                onRetry: () => ref.invalidate(lecturesProvider),
              ),
              data: (items) => items.isEmpty
                  ? const _EmptyTeacherLectures()
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                      itemCount: items.length + 1,
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return const Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: Text(
                              'محاضراتي',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          );
                        }
                        final lecture = items[index - 1];
                        return _TeacherLectureCard(lecture: lecture);
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TeacherLectureCard extends StatelessWidget {
  const _TeacherLectureCard({required this.lecture});

  final Lecture lecture;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: () => context.push('/lectures/${lecture.id}'),
        leading: const CircleAvatar(
          backgroundColor: AppTheme.primaryTint,
          child: Icon(Icons.play_lesson_rounded, color: AppTheme.primary),
        ),
        title: Text(
          lecture.title,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text('الصف ${lecture.grade}'),
        trailing: const Icon(Icons.chevron_left_rounded),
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
          Icon(
            Icons.menu_book_outlined,
            size: 44,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 10),
          const Text(
            'لم تضف أي محاضرات بعد',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'أنشئ محاضرتك الأولى وارفع ملفاتها.',
            style: TextStyle(color: BorhanColors.of(context).muted),
          ),
        ],
      ),
    ),
  );
}
