import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/theme/borhan_theme.dart';
import '../providers/student_providers.dart';

/// Says the plan has ended and takes the code that renews it.
///
/// The app never locks silently: a student whose plan has run out sees why the
/// lectures stopped opening and what to do about it, and the code from the
/// administrator extends the plan from here.
class PlanBanner extends ConsumerStatefulWidget {
  const PlanBanner({super.key, required this.endsAt});

  /// The date the plan ran to, shown so the student knows what ran out.
  final DateTime? endsAt;

  @override
  ConsumerState<PlanBanner> createState() => _PlanBannerState();
}

class _PlanBannerState extends ConsumerState<PlanBanner> {
  final _codeController = TextEditingController();
  bool _renewing = false;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _renew() async {
    final code = _codeController.text.trim();
    if (code.isEmpty || _renewing) return;
    setState(() => _renewing = true);
    try {
      final endsAt = await ref
          .read(studentRepositoryProvider)
          .renewPlan(code: code);
      ref.invalidate(currentStudentProvider);
      if (!mounted) return;
      _codeController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تجديد الباقة لحد ${_date(endsAt)}.')),
      );
    } on AppFailure catch (failure) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failure.message)),
      );
    } finally {
      if (mounted) setState(() => _renewing = false);
    }
  }

  static String _date(DateTime value) =>
      '${value.day}/${value.month}/${value.year}';

  @override
  Widget build(BuildContext context) {
    final endsAt = widget.endsAt;
    final colors = BorhanColors.of(context);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      // A tinted panel that flips with the theme: the light-mode constant went
      // pale blue under near-white text in dark mode.
      color: colors.blueSoft,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.event_busy_rounded, color: colors.blue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    endsAt == null
                        ? 'الباقة انتهت.'
                        : 'الباقة انتهت في ${_date(endsAt)}.',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: colors.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'المحاضرات اللي فتحتها قبل كده لسه متاحة. اللي بعد كده محتاج تجديد: '
              'خد كود من المدرس أو الأدمن واكتبه هنا.',
              style: TextStyle(color: colors.muted),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('renewal-code'),
              controller: _codeController,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'كود التجديد',
                prefixIcon: Icon(Icons.vpn_key_rounded),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const Key('renew-plan'),
              onPressed: _renewing ? null : _renew,
              icon: const Icon(Icons.autorenew_rounded),
              label: Text(_renewing ? 'جارٍ التجديد...' : 'تجديد الباقة'),
            ),
          ],
        ),
      ),
    );
  }
}
