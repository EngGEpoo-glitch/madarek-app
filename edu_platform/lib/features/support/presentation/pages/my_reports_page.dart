import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/borhan_theme.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/utils/date_label.dart';
import '../../domain/models/support_report.dart';
import '../providers/support_providers.dart';

/// What a student filed from the support chat, and where the team has got to
/// with it. Read-only: the team moves the status.
class MyReportsPage extends ConsumerWidget {
  const MyReportsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reports = ref.watch(supportReportsProvider);
    return RoleDashboard(
      role: UserRole.student,
      child: reports.when(
        loading: () => const LoadingView(),
        error: (error, stackTrace) => ErrorView(
          message: error is AppFailure ? error.message : 'تعذر تحميل بلاغاتك.',
          onRetry: () => ref.invalidate(supportReportsProvider),
        ),
        data: (items) => items.isEmpty
            ? const _EmptyReports()
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                children: [
                  Text(
                    'بلاغاتي (${items.length})',
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'كل مشكلة أرسلتها للفريق وحالتها الآن.',
                    style: TextStyle(fontSize: 12, color: BorhanColors.of(context).muted),
                  ),
                  const SizedBox(height: 14),
                  for (final report in items) _MyReportCard(report: report),
                ],
              ),
      ),
    );
  }
}

class _MyReportCard extends StatelessWidget {
  const _MyReportCard({required this.report});

  final SupportReport report;

  // The status colour is drawn as an icon and as a 10% chip, so it has to be
  // the mode's own accent: the light navy disappears on the dark card.
  Color _tint(BuildContext context) => switch (report.status) {
    SupportStatus.newReport => const Color(0xFFE49828),
    SupportStatus.open => BorhanColors.of(context).blue,
    SupportStatus.closed => const Color(0xFF18A874),
  };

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
                Expanded(
                  child: Text(
                    report.summary,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: _tint(context).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    supportStatusLabel(report.status),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _tint(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              formatDateTimeAr(report.createdAt),
              style: TextStyle(fontSize: 11, color: BorhanColors.of(context).muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyReports extends StatelessWidget {
  const _EmptyReports();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.support_agent_rounded,
            size: 44,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 10),
          const Text(
            'لا توجد بلاغات',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'إن واجهت مشكلة، أبلغ الفريق من محادثة الدعم الفني وستجدها هنا.',
            textAlign: TextAlign.center,
            style: TextStyle(color: BorhanColors.of(context).muted),
          ),
        ],
      ),
    ),
  );
}

/// "05/12/2026 الساعة 10:30" — plain digits, no neutral punctuation for an
/// Arabic line to reorder.
