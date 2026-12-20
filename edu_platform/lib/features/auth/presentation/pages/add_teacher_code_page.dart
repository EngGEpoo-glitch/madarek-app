import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/borhan_theme.dart';
import '../../data/student_email_auth_service.dart';

typedef AddTeacherCodeCallback = Future<void> Function(String code);

/// A signed-in student links themselves to another teacher with a fresh
/// one-time code. The code is spent in the same transaction as the
/// enrollment (see StudentEmailAuthService.redeemAdditionalTeacherCode),
/// so it cannot link a second student afterwards. After adding, the
/// student picks between their teachers on the chooser page.
/// Colours come from BorhanColors only, so light and dark stay as designed.
class AddTeacherCodePage extends StatefulWidget {
  const AddTeacherCodePage({super.key, this.onAdd});

  /// Injectable for widget tests; null uses the Firebase service.
  final AddTeacherCodeCallback? onAdd;

  @override
  State<AddTeacherCodePage> createState() => _AddTeacherCodePageState();
}

class _AddTeacherCodePageState extends State<AddTeacherCodePage> {
  final _code = TextEditingController();
  bool _busy = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _code.text.trim().toUpperCase();
    if (code.length != 8) {
      setState(() => _error = 'كود التفعيل 8 حروف وأرقام، راجعه من مدرسك.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final add =
          widget.onAdd ?? StudentEmailAuthService().redeemAdditionalTeacherCode;
      await add(code);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _done = true;
      });
    } on StudentEmailAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'تعذر ربط الكود. اتأكد منه وحاول تاني.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('إضافة مدرس تاني')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Icon(
              _done ? Icons.school_rounded : Icons.school_outlined,
              size: 56,
              color: _done ? colors.success : colors.gold,
            ),
            const SizedBox(height: 16),
            Text(
              _done
                  ? 'تمام، اتربطت بمدرسك الجديد. اختر هتدخل عند مين النهاردة.'
                  : 'عندك كود من مدرس تاني؟ اكتبه هنا وهنربط حسابك بيه، وتقدر تختار بين مدرسيك بعد كده.',
              style: TextStyle(
                color: colors.ink,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            if (!_done) ...[
              TextField(
                controller: _code,
                decoration: const InputDecoration(
                  labelText: 'كود التفعيل من مدرسك الجديد',
                  helperText: 'الكود بيتربط بحسابك مرة واحدة بس.',
                ),
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _busy ? null : _submit(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: colors.danger)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('add-teacher-code-submit'),
                onPressed: _busy ? null : _submit,
                child: Text(_busy ? 'جاري الربط…' : 'ربط الكود'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => context.go('/student'),
                child: const Text('الرجوع للرئيسية'),
              ),
            ] else
              FilledButton(
                key: const Key('add-teacher-code-choose'),
                onPressed: () => context.go('/student/choose-teacher'),
                child: const Text('اختر مدرسك'),
              ),
          ],
        ),
      ),
    );
  }
}
