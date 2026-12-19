import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/lecture_content_provider.dart';
import '../../../../core/providers/lecture_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/borhan_logo.dart';
import '../../../../core/theme/borhan_theme.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/lecture.dart';
import '../../../../features/lecture/domain/lecture_gate.dart';
import '../../../../shared/models/lecture_progress.dart';
import '../../domain/models/student_profile.dart';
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
    final passedGates = ref.watch(passedQuizGateLectureIdsProvider);

    return RoleDashboard(
      role: UserRole.student,
      child: Column(
        children: [
          if (student.asData?.value.planEnded ?? false)
            PlanBanner(endsAt: student.asData?.value.subscriptionEndsAt),
          student.when(
            data: (profile) => _StudentHero(profile: profile),
            loading: () => const _StudentHeroLoading(),
            error: (error, stackTrace) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                error is AppFailure
                    ? error.message
                    : 'تعذر تحميل بيانات الطالب.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
          const XpSummaryCard(),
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
                  passedGateLectureIds:
                      passedGates.asData?.value ?? const {},
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StudentHero extends StatelessWidget {
  const _StudentHero({required this.profile});

  final StudentProfile profile;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.primary,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'أهلًا بك في برهان',
                  style: TextStyle(
                    color: AppTheme.accent,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  profile.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'رقم الطالب: ${profile.id} • الصف ${profile.grade}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Container(
            width: 54,
            height: 54,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: BorhanLogo(size: 34),
          ),
        ],
      ),
    );
  }
}

class _StudentHeroLoading extends StatelessWidget {
  const _StudentHeroLoading();

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Container(
      height: 104,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.hairline),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('جارٍ تجهيز حسابك...'),
          SizedBox(height: 12),
          LinearProgressIndicator(),
        ],
      ),
    );
  }
}

class _StudentLectureList extends StatelessWidget {
  const _StudentLectureList({
    required this.lectures,
    required this.progress,
    required this.passedGateLectureIds,
  });

  final List<Lecture> lectures;
  final Map<String, LectureProgress> progress;
  final Set<String> passedGateLectureIds;

  @override
  Widget build(BuildContext context) {
    if (lectures.isEmpty) {
      return const _EmptyLectures();
    }

    final completed = lectures
        .where((lecture) => progress[lecture.id]?.completed ?? false)
        .length;

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: lectures.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'محاضراتك',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                ),
                _StatusPill(label: '$completed من ${lectures.length} مكتملة'),
              ],
            ),
          );
        }

        final lectureIndex = index - 1;
        final lecture = lectures[lectureIndex];
        final previous = lectureIndex == 0
            ? null
            : lectures[lectureIndex - 1];
        final previousProgress = previous == null
            ? null
            : progress[previous.id];
        // A quiz on the previous lecture outranks the video: the next
        // lecture opens only past 70% in that quiz. Without a quiz, 80%
        // watched is the gate.
        final gate = nextLectureGate(
          isFirst: lectureIndex == 0,
          previousHasQuiz: previous?.hasQuiz ?? false,
          previousWatchedPercent: previousProgress?.watchedPercent ?? 0,
          previousQuizPassed:
              previous != null && passedGateLectureIds.contains(previous.id),
        );
        final isUnlocked = gate == NextLectureGate.open;
        final ownProgress = progress[lecture.id];
        final watched = (ownProgress?.watchedPercent ?? 0).clamp(0.0, 1.0);
        final isCompleted = ownProgress?.completed ?? false;
        final colors = BorhanColors.of(context);

        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            onTap: isUnlocked
                ? () => context.push('/lectures/${lecture.id}')
                : null,
            borderRadius: BorderRadius.circular(BorhanRadius.card),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isUnlocked
                              ? AppTheme.primaryTint
                              : colors.inset,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          isCompleted
                              ? Icons.check_rounded
                              : isUnlocked
                              ? Icons.play_arrow_rounded
                              : Icons.lock_rounded,
                          color: isCompleted
                              ? colors.success
                              : isUnlocked
                              ? AppTheme.primary
                              : colors.muted,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'المحاضرة ${lectureIndex + 1}',
                              style: BorhanType.caption.copyWith(
                                color: colors.muted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              lecture.title,
                              style: BorhanType.cardTitle.copyWith(
                                color: colors.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              isUnlocked
                                  ? 'الصف ${lecture.grade} • ${ownProgress == null ? 'لم تبدأ بعد' : '${(watched * 100).round()}% مكتمل'}'
                                  : gate == NextLectureGate.passPreviousQuiz
                                  ? 'مقفولة — عدّي 70٪ في كويز المحاضرة السابقة'
                                  : 'مقفولة — أكمل 80٪ من المحاضرة السابقة',
                              style: BorhanType.secondary.copyWith(
                                color: colors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _StatusPill(
                        label: isCompleted
                            ? 'مكتملة'
                            : isUnlocked
                            ? watched > 0
                                  ? 'قيد التقدم'
                                  : 'متاحة'
                            : 'مقفولة',
                        success: isCompleted,
                      ),
                    ],
                  ),
                  if (isUnlocked && watched > 0) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: watched,
                        minHeight: 7,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, this.success = false});

  final String label;
  final bool success;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: success
            ? colors.success.withValues(alpha: 0.12)
            : colors.blueSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: BorhanType.chip.copyWith(
          color: success ? colors.success : colors.blue,
        ),
      ),
    );
  }
}

class _EmptyLectures extends StatelessWidget {
  const _EmptyLectures();

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Center(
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
              'لا توجد محاضرات متاحة حاليًا.',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 5),
            Text(
              'ستظهر محاضراتك هنا فور إضافتها من المدرس.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
