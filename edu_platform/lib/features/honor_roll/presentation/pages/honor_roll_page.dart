import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/borhan_theme.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/xp_award.dart';
import '../../domain/models/honor_roll.dart';
import '../providers/honor_roll_providers.dart';

/// The teacher's monthly honor roll: the five students who earned the most XP
/// this month, ranked from the award documents themselves.
///
/// The screen names the month it is showing and says so when fewer than five
/// students earned anything, instead of filling the list with students who have
/// no XP and implying they placed.
class HonorRollPage extends ConsumerStatefulWidget {
  const HonorRollPage({super.key});

  @override
  ConsumerState<HonorRollPage> createState() => _HonorRollPageState();
}

class _HonorRollPageState extends ConsumerState<HonorRollPage> {
  int _shown = HonorRoll.pageSize;

  @override
  Widget build(BuildContext context) {
    final honorRoll = ref.watch(honorRollProvider);

    return RoleDashboard(
      role: UserRole.teacher,
      child: honorRoll.when(
        loading: () => const LoadingView(),
        error: (error, stackTrace) => ErrorView(
          message: error is AppFailure
              ? error.message
              : 'تعذر تحميل لوحة الشرف.',
          onRetry: () => ref.invalidate(honorRollProvider),
        ),
        data: (roll) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'لوحة الشرف',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                _MonthChip(month: roll.month),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'أعلى الطلاب في نقاط الخبرة خلال هذا الشهر.',
              style: TextStyle(color: BorhanColors.of(context).muted),
            ),
            const SizedBox(height: 12),
            if (roll.isEmpty)
              _EmptyHonorRoll(roll: roll)
            else ...[
              for (var index = 0;
                  index < roll.entries.length && index < _shown;
                  index++)
                _RankedStudent(
                  rank: index + 1,
                  entry: roll.entries[index],
                ),
              if (roll.entries.length > _shown) ...[
                const SizedBox(height: 4),
                OutlinedButton.icon(
                  key: const Key('load-more-honor-roll'),
                  onPressed: () => setState(
                    () => _shown = _shown + HonorRoll.pageSize,
                  ),
                  icon: const Icon(Icons.expand_more_rounded),
                  label: const Text('عرض بقية الترتيب'),
                ),
              ],
              const SizedBox(height: 8),
              _Footnote(roll: roll),
            ],
          ],
        ),
      ),
    );
  }
}

/// The month the list covers, so nobody has to guess which standings these are.
class _MonthChip extends StatelessWidget {
  const _MonthChip({required this.month});

  final HonorRollMonth month;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      key: const Key('honor-roll-month'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.calendar_month_rounded, size: 15, color: primary),
          const SizedBox(width: 5),
          Text(
            month.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _RankedStudent extends StatelessWidget {
  const _RankedStudent({required this.rank, required this.entry});

  final int rank;
  final HonorRollEntry entry;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: Key('honor-rank-${entry.studentId}'),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _rankColor(rank),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$rank',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: rank <= 3 ? AppTheme.ink : AppTheme.primary,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    xpPointsLabel(entry.points),
                    style: TextStyle(
                      fontSize: 12,
                      color: BorhanColors.of(context).muted,
                    ),
                  ),
                ],
              ),
            ),
            if (rank == 1)
              const Icon(
                Icons.emoji_events_rounded,
                color: AppTheme.accent,
                size: 22,
              ),
          ],
        ),
      ),
    );
  }

  static Color _rankColor(int rank) => switch (rank) {
    1 => AppTheme.accent,
    2 => const Color(0xFFB9C0CE),
    3 => const Color(0xFFD08A57),
    _ => AppTheme.primaryTint,
  };
}

/// Says how much of the class the list covers, and why it is short when it is.
class _Footnote extends StatelessWidget {
  const _Footnote({required this.roll});

  final HonorRoll roll;

  @override
  Widget build(BuildContext context) {
    return Row(
      key: const Key('honor-roll-note'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.info_outline_rounded,
          size: 16,
          color: BorhanColors.of(context).muted,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            honorRollFootnote(roll),
            style: TextStyle(fontSize: 12, color: BorhanColors.of(context).muted),
          ),
        ),
      ],
    );
  }
}

/// The line under the list: honest about a short list and about a full one.
String honorRollFootnote(HonorRoll roll) {
  final month = roll.month.label;
  final shown = roll.studentsWithXp;
  if (shown == 1) {
    return 'طالب واحد فقط لديه نقاط في $month، لذلك تظهر لوحة الشرف بطالب واحد.';
  }
  if (shown == 2) {
    return 'طالبان فقط لديهما نقاط في $month، لذلك تظهر لوحة الشرف بطالبين.';
  }
  if (shown <= HonorRoll.pageSize) {
    return '$shown طلاب فقط لديهم نقاط في $month، لذلك تظهر لوحة الشرف بهم.';
  }
  return 'ترتيب ${studentCountLabel(shown)} لديهم نقاط في $month، من الأعلى للأقل.';
}

class _EmptyHonorRoll extends StatelessWidget {
  const _EmptyHonorRoll({required this.roll});

  final HonorRoll roll;

  @override
  Widget build(BuildContext context) {
    final hasStudents = roll.classSize > 0;
    return Center(
      key: const Key('honor-roll-empty'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 40, 12, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.emoji_events_outlined,
              size: 44,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 10),
            Text(
              hasStudents
                  ? 'لا يوجد طلاب لديهم نقاط في ${roll.month.label} بعد'
                  : 'لا يوجد طلاب لديك بعد',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              hasStudents
                  ? 'ستظهر لوحة الشرف بمجرد أن يحصل طلابك على نقاط من المحاضرات والاختبارات.'
                  : 'سيظهر هنا ترتيب طلابك بنقاط الخبرة كل شهر.',
              textAlign: TextAlign.center,
              style: TextStyle(color: BorhanColors.of(context).muted),
            ),
          ],
        ),
      ),
    );
  }
}
