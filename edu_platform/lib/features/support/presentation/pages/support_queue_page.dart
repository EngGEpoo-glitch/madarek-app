import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../domain/models/support_report.dart';
import '../providers/support_providers.dart';

/// The team's side of the support chat: every problem a student filed, the
/// conversation behind it, and the switch that says whether it is handled.
class SupportQueuePage extends ConsumerWidget {
  const SupportQueuePage({super.key, required this.role});

  final UserRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reports = ref.watch(supportReportsProvider);
    return RoleDashboard(
      role: role,
      child: reports.when(
        loading: () => const LoadingView(),
        error: (error, stackTrace) => ErrorView(
          message: error is AppFailure ? error.message : 'تعذر تحميل البلاغات.',
          onRetry: () => ref.invalidate(supportReportsProvider),
        ),
        data: (items) => items.isEmpty
            ? const _EmptyQueue()
            : _QueueList(reports: items),
      ),
    );
  }
}

class _QueueList extends StatelessWidget {
  const _QueueList({required this.reports});

  final List<SupportReport> reports;

  @override
  Widget build(BuildContext context) {
    final fresh = reports
        .where((report) => report.status == SupportStatus.newReport)
        .toList();
    final open = reports
        .where((report) => report.status == SupportStatus.open)
        .toList();
    final closed = reports
        .where((report) => report.status == SupportStatus.closed)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
      children: [
        Text(
          'بلاغات الدعم الفني (${reports.length})',
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'كل بلاغ وصل من محادثة الدعم، مع ما كتبه صاحبه.',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 14),
        if (fresh.isNotEmpty) ...[
          _SectionLabel(label: 'جديد (${fresh.length})'),
          for (final report in fresh) _ReportTile(report: report),
        ],
        if (open.isNotEmpty) ...[
          _SectionLabel(label: 'قيد المعالجة (${open.length})'),
          for (final report in open) _ReportTile(report: report),
        ],
        if (closed.isNotEmpty) ...[
          _SectionLabel(label: 'تم (${closed.length})'),
          for (final report in closed) _ReportTile(report: report),
        ],
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      label,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
    ),
  );
}

class _ReportTile extends ConsumerStatefulWidget {
  const _ReportTile({required this.report});

  final SupportReport report;

  @override
  ConsumerState<_ReportTile> createState() => _ReportTileState();
}

class _ReportTileState extends ConsumerState<_ReportTile> {
  bool _saving = false;

  SupportReport get report => widget.report;

  Color get _tint => switch (report.status) {
    SupportStatus.newReport => const Color(0xFFE49828),
    SupportStatus.open => const Color(0xFF5B4FE9),
    SupportStatus.closed => const Color(0xFF18A874),
  };

  IconData get _icon => switch (report.status) {
    SupportStatus.newReport => Icons.mark_email_unread_outlined,
    SupportStatus.open => Icons.build_circle_outlined,
    SupportStatus.closed => Icons.check_circle_outline,
  };

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        shape: const Border(),
        leading: CircleAvatar(
          backgroundColor: _tint.withValues(alpha: 0.12),
          child: Icon(_icon, color: _tint),
        ),
        title: Text(
          report.subjectLine,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(
              report.summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.grey.shade700),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _StatusChip(status: report.status, tint: _tint),
                Text(
                  _raisedByLine(report),
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
                Text(
                  _formatDate(report.createdAt),
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ],
            ),
          ],
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (report.transcript.isEmpty)
                  Text(
                    'لم تُحفظ رسائل مع هذا البلاغ.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                for (final message in report.transcript)
                  _TranscriptBubble(message: message),
                const SizedBox(height: 6),
                _StatusActions(
                  status: report.status,
                  saving: _saving,
                  onPressed: _moveTo,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _moveTo(SupportStatus status) async {
    setState(() => _saving = true);
    try {
      await ref
          .read(supportRepositoryProvider)
          .setStatus(report.id, status);
      ref.invalidate(supportReportsProvider);
      if (!mounted) return;
      _showSnack(
        status == SupportStatus.closed ? 'تم إغلاق البلاغ.' : 'تم تحديث حالة البلاغ.',
      );
    } on AppFailure catch (failure) {
      if (!mounted) return;
      _showSnack(failure.message);
    } catch (_) {
      if (!mounted) return;
      _showSnack('تعذر تحديث حالة البلاغ. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _StatusActions extends StatelessWidget {
  const _StatusActions({
    required this.status,
    required this.saving,
    required this.onPressed,
  });

  final SupportStatus status;
  final bool saving;
  final void Function(SupportStatus status) onPressed;

  @override
  Widget build(BuildContext context) => switch (status) {
    SupportStatus.newReport => FilledButton.icon(
      onPressed: saving ? null : () => onPressed(SupportStatus.open),
      icon: const Icon(Icons.build_circle_outlined, size: 19),
      label: const Text('بدء المعالجة'),
    ),
    SupportStatus.open => FilledButton.icon(
      onPressed: saving ? null : () => onPressed(SupportStatus.closed),
      icon: const Icon(Icons.check_circle_outline, size: 19),
      label: const Text('إغلاق البلاغ'),
    ),
    SupportStatus.closed => OutlinedButton.icon(
      onPressed: saving ? null : () => onPressed(SupportStatus.open),
      icon: const Icon(Icons.replay_rounded, size: 19),
      label: const Text('إعادة فتح البلاغ'),
    ),
  };
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status, required this.tint});

  final SupportStatus status;
  final Color tint;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: tint.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      supportStatusLabel(status),
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: tint),
    ),
  );
}

class _TranscriptBubble extends StatelessWidget {
  const _TranscriptBubble({required this.message});

  final SupportMessage message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Align(
      alignment: message.fromUser
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: message.fromUser
              ? colorScheme.surfaceContainerHighest
              : colorScheme.primary.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message.fromUser ? 'الطالب' : 'المساعد',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 2),
            Text(message.text),
          ],
        ),
      ),
    );
  }
}

class _EmptyQueue extends StatelessWidget {
  const _EmptyQueue();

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
            'سيظهر هنا أي طالب يبلّغ عن مشكلة من محادثة الدعم الفني.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ],
      ),
    ),
  );
}

String _raisedByLine(SupportReport report) =>
    report.raisedByName.isEmpty ? 'بلاغ' : 'من ${report.raisedByName}';

/// "05/12/2026 الساعة 10:30" — plain digits with no neutral punctuation, which
/// an Arabic line would otherwise reorder.
String _formatDate(DateTime? date) {
  if (date == null) return 'تاريخ غير معروف';
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '$day/$month/${date.year} الساعة $hour:$minute';
}
