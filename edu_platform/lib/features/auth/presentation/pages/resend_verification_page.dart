import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/borhan_theme.dart';
import '../../data/student_email_auth_service.dart';

typedef ResendVerificationCallback = Future<void> Function(
  String email,
  String password,
);

/// Where a student whose email is not verified yet lands instead of a dead
/// end: they sign in with their email and password once, a fresh
/// verification link is mailed, and they go back to the login screen.
/// Colours come from BorhanColors only, so light and dark stay as designed.
class ResendVerificationPage extends StatefulWidget {
  const ResendVerificationPage({super.key, this.initialEmail, this.onResend});

  /// Prefilled when the student arrives from a refused login or from the
  /// registration success screen.
  final String? initialEmail;

  /// Injectable for widget tests; null uses the Firebase service.
  final ResendVerificationCallback? onResend;

  @override
  State<ResendVerificationPage> createState() => _ResendVerificationPageState();
}

class _ResendVerificationPageState extends State<ResendVerificationPage> {
  late final _email = TextEditingController(text: widget.initialEmail ?? '');
  final _password = TextEditingController();
  bool _busy = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = 'اكتب بريدًا إلكترونيًا صحيحًا (Gmail أو غيره).');
      return;
    }
    if (_password.text.isEmpty) {
      setState(() => _error = 'اكتب كلمة السر اللي سجلت بيها.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final resend =
          widget.onResend ?? StudentEmailAuthService().resendVerificationEmail;
      await resend(email, _password.text);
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
        _error = 'تعذر إرسال اللينك. حاول تاني.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('تفعيل الإيميل')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Icon(
              _done
                  ? Icons.mark_email_read_outlined
                  : Icons.mark_email_unread_outlined,
              size: 56,
              color: _done ? colors.success : colors.gold,
            ),
            const SizedBox(height: 16),
            Text(
              _done
                  ? 'بعتنا لينك تفعيل جديد على إيميلك. افتح اللينك وبعدين ادخل بإيميلك وكلمة السر.'
                  : 'إيميلك لسه مش متفعل. اكتب إيميلك وكلمة السر وهنبعتلك لينك تفعيل جديد.',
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
                controller: _email,
                decoration: const InputDecoration(
                  labelText: 'البريد الإلكتروني (Gmail أو غيره)',
                ),
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                decoration: const InputDecoration(labelText: 'كلمة السر'),
                obscureText: true,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _busy ? null : _submit(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: colors.danger)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('resend-verification-submit'),
                onPressed: _busy ? null : _submit,
                child: Text(
                  _busy ? 'جاري الإرسال…' : 'إعادة إرسال لينك التفعيل',
                ),
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton(
              key: const Key('resend-verification-back-to-login'),
              onPressed: () => context.go('/login'),
              child: const Text('الرجوع لتسجيل الدخول'),
            ),
          ],
        ),
      ),
    );
  }
}
