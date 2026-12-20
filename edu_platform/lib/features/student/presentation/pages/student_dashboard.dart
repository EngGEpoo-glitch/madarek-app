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
import '../../../../features/lecture/domain/lecture_list_state.dart';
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
                  passedGateLectureIds: passedGates.asData?.value ?? const {},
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

    // Each lecture is its own numbered unit, no continuous line between
    // them; the current one carries the gold frame. States come from the
    // same sequential gate as before.
    final entries = lectureListEntries(
      lectures: lectures,
      progress: progress,
      passedGateLectureIds: passedGateLectureIds,
    );
    final done = entries
        .where((entry) => entry.state == LectureListState.done)
        .length;

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: entries.length + 1,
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
                _StatusPill(label: '$done من ${entries.length} خلصت'),
              ],
            ),
          );
        }
        return _LectureUnit(entry: entries[index - 1]);
      },
    );
  }
}

/// One lecture as a separate unit: its number, its state, and — when
/// locked — the plain reason: finish the one before it first.
class _LectureUnit extends StatelessWidget {
  const _LectureUnit({required this.entry});

  final LectureListEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    final lecture = entry.lecture;
    final done = entry.state == LectureListState.done;
    final current = entry.state == LectureListState.current;
    final locked = entry.state == LectureListState.locked;

    return Container(
      margin: const EdgeInsets.only(bottom: BorhanSpace.md),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(BorhanRadius.card),
        border: Border.all(
          color: current ? colors.gold : colors.hairline,
          width: current ? 2 : 1,
        ),
        boxShadow: current
            ? [
                BoxShadow(
                  color: colors.gold.withValues(alpha: 0.22),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: InkWell(
        onTap: entry.isOpen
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
                      color: done
                          ? colors.blue
                          : current
                          ? colors.gold
                          : colors.inset,
                      shape: BoxShape.circle,
                    ),
                    child: done
                        ? Icon(
                            Icons.check_rounded,
                            color: colors.onBlue,
                            size: 24,
                          )
                        : locked
                        ? Icon(
                            Icons.lock_rounded,
                            color: colors.muted,
                            size: 20,
                          )
                        : Text(
                            '${entry.number}',
                            style: BorhanType.section.copyWith(
                              color: colors.goldInk,
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'المحاضرة ${entry.number}',
                          style: BorhanType.caption.copyWith(
                            color: current ? colors.goldDeep : colors.muted,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          lecture.title,
                          style: BorhanType.cardTitle.copyWith(
                            color: locked ? colors.muted : colors.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          entry.subtitle,
                          style: BorhanType.secondary.copyWith(
                            color: colors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusPill(
                    label: switch (entry.state) {
                      LectureListState.done => 'خلصت',
                      LectureListState.current => 'دورك',
                      LectureListState.locked => 'مقفولة',
                    },
                    success: done,
                    gold: current,
                  ),
                ],
              ),
              if (entry.isOpen && entry.watchedPercent > 0) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: entry.watchedPercent,
                    minHeight: 7,
                    color: done ? colors.blue : colors.gold,
                    backgroundColor: colors.inset,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    this.success = false,
    this.gold = false,
  });

  final String label;
  final bool success;
  final bool gold;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: gold
            ? colors.gold
            : success
            ? colors.success.withValues(alpha: 0.12)
            : colors.blueSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: BorhanType.chip.copyWith(
          color: gold
              ? colors.goldInk
              : success
              ? colors.success
              : colors.blue,
          fontWeight: FontWeight.w800,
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
