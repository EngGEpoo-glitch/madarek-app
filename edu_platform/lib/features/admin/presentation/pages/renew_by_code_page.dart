import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/theme/borhan_theme.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_message.dart';
import '../../domain/models/limited_admin.dart';
import '../providers/admin_providers.dart';

/// Renewal by code alone. The limited admin types a code and learns only
/// that it renewed: no student name, phone, grade or end date is read or
/// shown, here or in the rules behind it. A used student code extends the
/// student's plan by a month; an unused code from a teacher's batch
/// extends that code's own validity by a month.
class RenewByCodePage extends ConsumerStatefulWidget {
  const RenewByCodePage({super.key});

  @override
  ConsumerState<RenewByCodePage> createState() => _RenewByCodePageState();
}

class _RenewByCodePageState extends ConsumerState<RenewByCodePage> {
  final _codeController = TextEditingController();
  bool _isRenewing = false;
  String? _result;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'تجديد بالكود',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 5),
                Text(
                  'اكتب الكود بس، والتجديد هيتم شهر كامل من غير ما تشوف أي بيانات طالب. كود طالب مستخدم بيجدد اشتراكه، وكود لسه ما اتستخدمش من باقة مدرس بيجدد صلاحية الكود نفسه.',
                  style: TextStyle(color: BorhanColors.of(context).muted),
                ),
                const SizedBox(height: 18),
                TextField(
                  key: const Key('renew-code-field'),
                  controller: _codeController,
                  textCapitalization: TextCapitalization.characters,
                  textDirection: TextDirection.ltr,
                  maxLength: 8,
                  decoration: const InputDecoration(
                    labelText: 'الكود',
                    hintText: '8 حروف وأرقام',
                    prefixIcon: Icon(Icons.confirmation_number_outlined),
                  ),
                ),
                const SizedBox(height: 8),
                AppButton.primary(
                  label: _isRenewing ? 'جارٍ التجديد...' : 'جدّد شهر',
                  icon: Icons.autorenew_rounded,
                  onPressed: _isRenewing ? null : _renew,
                ),
                if (_result != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    _result!,
                    key: const Key('renew-result'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _renew() async {
    final code = _codeController.text.trim().toUpperCase();
    if (code.length != 8) {
      showAppMessage(context, 'اكتب الكود كامل، 8 حروف وأرقام.');
      return;
    }
    setState(() {
      _isRenewing = true;
      _result = null;
    });
    try {
      final outcome = await ref
          .read(limitedAdminsRepositoryProvider)
          .renewByCode(code);
      if (!mounted) return;
      setState(() {
        _result = switch (outcome.kind) {
          RenewalByCodeKind.studentPlan => 'اتجدد اشتراك صاحب الكود شهر كامل.',
          RenewalByCodeKind.teacherCode => 'اتجددت صلاحية الكود شهر كامل.',
        };
      });
    } on AppFailure catch (failure) {
      if (mounted) showAppMessage(context, failure.message);
    } finally {
      if (mounted) setState(() => _isRenewing = false);
    }
  }
}
