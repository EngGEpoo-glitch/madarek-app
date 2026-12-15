import 'package:material_ui/material_ui.dart';
import '../../../../core/widgets/app_message.dart';
import '../../../update/presentation/widgets/update_widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/auth_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/borhan_theme.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_password_field.dart';
import '../../../../shared/models/app_user.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        // The page follows the theme: the light wash and the dark navy are the
        // same gradient with the identity's own tokens.
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              BorhanColors.of(context).page,
              BorhanColors.of(context).pageBottom,
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      child: Container(
                        width: 68,
                        height: 68,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppTheme.primary,
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: const [
                          BoxShadow(
                            color: AppTheme.primaryShadow,
                            blurRadius: 22,
                            offset: Offset(0, 9),
                          ),
                        ],
                      ),
                        // The approved brand mark, not a stand-in icon: the
                        // cream artwork on the navy tile is the identity the
                        // owner signed off on.
                        child: Image.asset(
                          'assets/brand/mark.png',
                          width: 38,
                          height: 38,
                          filterQuality: FilterQuality.high,
                          semanticLabel: 'برهان',
                        ),
                      ),
                    ),
                    const UpdateBanner(),
                    const SizedBox(height: 20),
                    Text(
                      'مرحبًا بك في برهان',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'امتحانات ودرجات ومتابعة من مدرستك',
                      style: TextStyle(color: BorhanColors.of(context).muted),
                    ),
                    const SizedBox(height: 26),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'تسجيل الدخول',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: _identifierController,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'البريد الإلكتروني أو كود الطالب',
                                prefixIcon: Icon(Icons.person_outline_rounded),
                              ),
                            ),
                            const SizedBox(height: 12),
                            AppPasswordField(
                              controller: _passwordController,
                              labelText: 'كلمة المرور (اختياري للطالب)',
                              prefixIcon: Icons.lock_outline_rounded,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _login(),
                            ),
                            const SizedBox(height: 16),
                            AppButton.primary(
                              onPressed: _isSubmitting ? null : _login,
                              label: _isSubmitting
                                  ? 'جارٍ تسجيل الدخول...'
                                  : 'دخول',
                              icon: Icons.login_rounded,
                            ),
                            const SizedBox(height: 6),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton(
                                onPressed: () =>
                                    context.push('/forgot-password'),
                                child: const Text('نسيت كلمة المرور؟'),
                              ),
                            ),
                            Text(
                              'المدرس والإدارة يدخلان بالبريد الإلكتروني، والطالب بكوده.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: BorhanColors.of(context).muted,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: () => context.go('/student/register'),
                              icon: const Icon(Icons.person_add_alt_1_rounded),
                              label: const Text('إنشاء حساب طالب جديد'),
                            ),
                            TextButton(
                              onPressed: () => context.push('/privacy'),
                              child: const Text('سياسة الخصوصية'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'اتصال آمن بحسابك على برهان',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: BorhanColors.of(context).faint,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const VersionLabel(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _login() async {
    final identifier = _identifierController.text.trim();
    final password = _passwordController.text.trim();
    // A student holds a code and nothing else: no email, no student number to
    // remember. Typing the code alone in the first field signs them in, and the
    // password box stays for staff.
    final codeOnly = !identifier.contains('@') && password.isEmpty;
    if (identifier.isEmpty || (!codeOnly && password.isEmpty)) {
      _showMessage('أدخل بيانات الدخول للمتابعة.');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final controller = ref.read(authControllerProvider.notifier);
      if (codeOnly) {
        await controller.loginWithCode(identifier);
      } else {
        await controller.login(identifier, password);
      }
      final user = ref.read(authControllerProvider);
      if (mounted && user != null) context.go(user.role.route);
    } on AppFailure catch (failure) {
      _showMessage(failure.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showMessage(String message) => showAppMessage(context, message);
}
