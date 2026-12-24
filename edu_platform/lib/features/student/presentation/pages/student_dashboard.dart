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
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../core/widgets/weak_connection_banner.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/lecture.dart';
import '../../../../features/lecture/domain/lecture_list_state.dart';
import '../../../../features/lecture/domain/watch_progress.dart';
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
          WeakConnectionBanner(
            visible: lectures.hasError,
            message: 'النت ضعيف — بنحاول نوصل… اللي شفته قبل كده لسه موجود',
          ),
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
                  'أهلًا بيك 👋',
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


enum _LectureFilter { all, open, done, locked, quiz, homework, exam }

class _StudentLectureList extends StatefulWidget {
  const _StudentLectureList({
    required this.lectures,
    required this.progress,
    required this.passedGateLectureIds,
  });

  final List<Lecture> lectures;
  final Map<String, LectureProgress> progress;
  final Set<String> passedGateLectureIds;

  @override
  State<_StudentLectureList> createState() => _StudentLectureListState();
}

class _StudentLectureListState extends State<_StudentLectureList> {
  String _query = '';
  final _searchController = TextEditingController();
  _LectureFilter _filter = _LectureFilter.all;

  bool _matches(LectureListEntry e) {
    final q = _query.trim();
    if (q.isNotEmpty && !e.lecture.title.contains(q)) return false;
    final types = e.lecture.assessmentTypes.isEmpty && e.lecture.hasQuiz
        ? const ['quiz']
        : e.lecture.assessmentTypes;
    return switch (_filter) {
      _LectureFilter.all => true,
      _LectureFilter.open => e.state == LectureListState.current,
      _LectureFilter.done => e.state == LectureListState.done,
      _LectureFilter.locked => e.state == LectureListState.locked,
      _LectureFilter.quiz => types.contains('quiz'),
      _LectureFilter.homework => types.contains('homework'),
      _LectureFilter.exam => types.contains('exam'),
    };
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.lectures.isEmpty) {
      return const EmptyStateView(
        title: 'لسه مفيش محاضرات هنا',
        message: 'أول ما المدرس ينزّل محاضرة جديدة هتظهر هنا على طول',
      );
    }
    final entries = lectureListEntries(
      lectures: widget.lectures,
      progress: widget.progress,
      passedGateLectureIds: widget.passedGateLectureIds,
    );
    final done = entries.where((e) => e.state == LectureListState.done).length;
    final current = entries
        .where((e) => e.state == LectureListState.current)
        .firstOrNull;
    final avgWatched = entries.isEmpty
        ? 0
        : (entries.fold<double>(0, (a, e) => a + e.watchedPercent) /
                  entries.length *
                  100)
              .round();
    final visible = entries.where(_matches).toList();
    final colors = BorhanColors.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (current != null) _ContinueCard(entry: current),
        const SizedBox(height: BorhanSpace.cardGap),
        Row(
          children: [
            _StatCard(value: '$done', label: 'محاضرة خلصت', color: colors.goldDeep),
            const SizedBox(width: BorhanSpace.cardGap),
            _StatCard(value: '$avgWatched%', label: 'متوسط مشاهدتك', color: colors.blue),
            const SizedBox(width: BorhanSpace.cardGap),
            _StatCard(
              value: '${entries.length}',
              label: 'محاضرة عندك',
              color: colors.success,
            ),
          ],
        ),
        const SizedBox(height: BorhanSpace.lg),
        Row(
          children: [
            const Expanded(
              child: Text(
                'اللي جاي عليك',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
            ),
            _StatusPill(label: '$done من ${entries.length} خلصت'),
          ],
        ),
        const SizedBox(height: BorhanSpace.cardGap),
        TextField(
          controller: _searchController,
          onChanged: (v) => setState(() => _query = v),
          decoration: const InputDecoration(
            hintText: 'دوّر باسم المحاضرة…',
            prefixIcon: Icon(Icons.search_rounded),
          ),
        ),
        const SizedBox(height: BorhanSpace.cardGap),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (filter, label) in const [
                (_LectureFilter.all, 'الكل'),
                (_LectureFilter.open, '🔓 مفتوحة'),
                (_LectureFilter.done, '✅ خلصت'),
                (_LectureFilter.locked, '🔒 مقفولة'),
                (_LectureFilter.quiz, '⚡ فيها كويز'),
                (_LectureFilter.homework, '📘 فيها واجب'),
                (_LectureFilter.exam, '🏁 فيها امتحان'),
              ]) ...[
                AppFilterChip(
                  label: label,
                  selected: _filter == filter,
                  onTap: () => setState(() => _filter = filter),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: BorhanSpace.cardGap),
        if (visible.isEmpty)
          EmptyStateView(
            title: '🔍 مفيش محاضرة بالاسم ده',
            message: 'جرّب اسم تاني أو امسح البحث والفلتر',
            actionLabel: 'امسح البحث والفلتر',
            onAction: () => setState(() {
              _searchController.clear();
              _query = '';
              _filter = _LectureFilter.all;
            }),
          )
        else
          for (final entry in visible) _LectureUnit(entry: entry),
      ],
    );
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({required this.entry});
  final LectureListEntry entry;

  @override
  Widget build(BuildContext context) {
    final percent = (entry.watchedPercent * 100).round();
    return Container(
      padding: const EdgeInsets.all(BorhanSpace.cardPadding),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF123A75), Color(0xFF1D529E)],
        ),
        borderRadius: BorderRadius.circular(BorhanRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '▶ كمّل من حيث وقفت',
            style: TextStyle(
              color: Color(0xFFF2C14E),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'المحاضرة ${entry.number} — ${entry.lecture.title}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            entry.watchedPercent > 0 || entry.lastPositionSeconds > 0
                ? 'الصف ${entry.lecture.grade} • وقفت عند '
                      '${positionClockLabel(entry.lastPositionSeconds)}'
                      ' • شاهدت فعليًا $percent%'
                : 'الصف ${entry.lecture.grade} • دي محاضرتك دلوقتي',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: entry.watchedPercent,
                    minHeight: 8,
                    color: const Color(0xFFF2C14E),
                    backgroundColor: Colors.white24,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '$percent%',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => context.push('/lectures/${entry.lecture.id}'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFF2C14E),
              foregroundColor: const Color(0xFF16151B),
              minimumSize: const Size.fromHeight(BorhanTouch.button),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(BorhanRadius.button),
              ),
            ),
            child: const Text('كمّل المحاضرة ▶'),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.value, required this.label, required this.color});
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(BorhanSpace.cardPadding),
        decoration: BoxDecoration(
          color: colors.inset,
          borderRadius: BorderRadius.circular(BorhanRadius.card),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted, fontSize: 12),
            ),
          ],
        ),
      ),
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

    return Opacity(
      opacity: locked ? 0.75 : 1,
      child: Container(
      margin: const EdgeInsets.only(bottom: BorhanSpace.cardGap),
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
            : () => ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('مقفولة: خلّص اللي قبلها الأول')),
              ),
        borderRadius: BorderRadius.circular(BorhanRadius.card),
        child: Padding(
          padding: const EdgeInsets.all(BorhanSpace.cardPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: done
                          ? colors.success.withValues(alpha: 0.13)
                          : current
                          ? colors.gold.withValues(alpha: 0.16)
                          : colors.inset,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: done
                        ? Icon(
                            Icons.check_rounded,
                            color: colors.success,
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
                              color: colors.goldDeep,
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
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            StatusBadge(
                              label: switch (entry.state) {
                                LectureListState.done => '✅ خلصت',
                                LectureListState.current => '🔓 مفتوحة',
                                LectureListState.locked => '🔒 مقفولة',
                              },
                              status: locked
                                  ? BorhanStatus.locked
                                  : BorhanStatus.success,
                            ),
                            for (final type
                                in (lecture.assessmentTypes.isEmpty &&
                                        lecture.hasQuiz
                                    ? const ['quiz']
                                    : lecture.assessmentTypes))
                              StatusBadge(
                                label: switch (type) {
                                  'homework' => '📘 واجب',
                                  'exam' => '🏁 امتحان',
                                  _ => '⚡ كويز بعدها',
                                },
                                status: switch (type) {
                                  'homework' => BorhanStatus.info,
                                  'exam' => BorhanStatus.danger,
                                  _ => BorhanStatus.gold,
                                },
                              ),
                          ],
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
              if (entry.isOpen) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: entry.watchedPercent,
                    minHeight: 7,
                    color: colors.gold,
                    backgroundColor: colors.inset,
                  ),
                ),
              ],
            ],
          ),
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

