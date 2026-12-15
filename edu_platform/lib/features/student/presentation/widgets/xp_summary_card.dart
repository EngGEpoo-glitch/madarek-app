import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/borhan_theme.dart';

import '../../../../core/error/failures.dart';
import '../../../../shared/models/xp_award.dart';
import '../providers/xp_providers.dart';

/// The student's XP total and the progress towards the next level.
class XpSummaryCard extends ConsumerWidget {
  const XpSummaryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final xp = ref.watch(studentXpProvider);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: xp.when(
          loading: () => const Row(
            children: [
              CircleAvatar(
                backgroundColor: AppTheme.primaryTint,
                child: Icon(Icons.stars_rounded, color: AppTheme.primary),
              ),
              SizedBox(width: 12),
              Expanded(child: Text('جارٍ تحميل نقاط الخبرة...')),
            ],
          ),
          error: (error, stackTrace) => Row(
            children: [
              const CircleAvatar(
                backgroundColor: AppTheme.primaryTint,
                child: Icon(Icons.stars_rounded, color: AppTheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  error is AppFailure
                      ? error.message
                      : 'تعذر تحميل نقاط الخبرة.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ),
          data: (summary) => _XpBody(summary: summary),
        ),
      ),
    );
  }
}

class _XpBody extends StatelessWidget {
  const _XpBody({required this.summary});

  final XpSummary summary;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const CircleAvatar(
              backgroundColor: AppTheme.primaryTint,
              child: Icon(Icons.stars_rounded, color: AppTheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'نقاط الخبرة',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '${summary.total} نقطة',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            Chip(
              label: Text('المستوى ${summary.level}'),
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppTheme.primary,
              ),
              backgroundColor: AppTheme.primaryTint,
              side: BorderSide.none,
            ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: summary.levelProgress,
            minHeight: 8,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'باقي ${summary.xpToNextLevel} نقطة للمستوى ${summary.level + 1}',
          style: TextStyle(fontSize: 12, color: BorhanColors.of(context).muted),
        ),
        const SizedBox(height: 4),
        Text(
          'محاضرة مكتملة +${XpValues.lectureCompleted} • '
          'واجب +${XpValues.homework} • '
          'امتحان +${XpValues.exam} • '
          'الكويز التدريبي بلا نقاط',
          style: TextStyle(fontSize: 12, color: BorhanColors.of(context).muted),
        ),
      ],
    );
  }
}
