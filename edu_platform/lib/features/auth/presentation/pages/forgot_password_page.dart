import 'package:material_ui/material_ui.dart';
import '../../../../core/widgets/app_message.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/borhan_theme.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/repository_providers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_button.dart';

class ForgotPasswordPage extends ConsumerStatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  ConsumerState<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends ConsumerState<ForgotPasswordPage> {
  final _emailController = TextEditingController();
  bool _isSending = false;
  String? _sentTo;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('استعادة كلمة المرور')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.lock_reset_rounded,
                        size: 46,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'نسيت كلمة المرور؟',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 8),
                      if (_sentTo == null) ...[
                        Text(
                          'أدخل البريد الإلكتروني المسجّل لحسابك، وسنرسل لك '
                          'رابطًا لتعيين كلمة مرور جديدة.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: BorhanColors.of(context).muted),
                        ),
                        const SizedBox(height: 18),
                        TextField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _send(),
                          decoration: const InputDecoration(
                            labelText: 'البريد الإلكتروني',
                            prefixIcon: Icon(Icons.mail_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: 16),
                        AppButton.primary(
                          label: _isSending ? 'جارٍ الإرسال...' : 'إرسال الرابط',
                          icon: Icons.send_rounded,
                          onPressed: _isSending ? null : _send,
                        ),
                      ] else ...[
                        Text(
                          'أرسلنا رابط إعادة تعيين كلمة المرور إلى:',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: BorhanColors.of(context).muted),
                        ),
                        const SizedBox(height: 6),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            _sentTo ?? '',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'افتح الرسالة واضغط الرابط لتعيين كلمة مرور جديدة. '
                          'لو لم تجدها، تحقق من مجلد البريد غير المرغوب فيه.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: BorhanColors.of(context).muted),
                        ),
                        const SizedBox(height: 18),
                        AppButton.secondary(
                          label: 'العودة لتسجيل الدخول',
                          icon: Icons.arrow_back_rounded,
                          onPressed: () => context.go('/login'),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        'حساب الطالب يُنشأ بكود التفعيل ولا يملك بريدًا '
                        'إلكترونيًا. لإعادة تعيين كلمة مرور طالب، تواصل مع '
                        'إدارة المنصة.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: BorhanColors.of(context).muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _send() async {
    final email = _emailController.text.trim();
    if (!email.contains('@') || email.length < 5) {
      _showMessage('أدخل بريدًا إلكترونيًا صحيحًا.');
      return;
    }

    setState(() => _isSending = true);
    try {
      await ref.read(authRepositoryProvider).sendPasswordResetEmail(email);
      if (!mounted) return;
      setState(() => _sentTo = email);
    } on AppFailure catch (failure) {
      if (mounted) _showMessage(failure.message);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  void _showMessage(String message) => showAppMessage(context, message);
}
