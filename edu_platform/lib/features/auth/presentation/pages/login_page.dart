import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/auth_provider.dart';
import '../../../../core/theme/borhan_theme.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_message.dart';
import '../../../../core/widgets/app_password_field.dart';
import '../../../../core/widgets/borhan_logo.dart';
import '../../../../core/widgets/theme_toggle_button.dart';
import '../../../../shared/models/app_user.dart';
import '../../../update/presentation/widgets/update_widgets.dart';
import '../../data/google_account_picker.dart';
import '../../data/student_email_auth_service.dart';

enum _Gate { student, teacher }

/// بوابتين بس: طالب أو مدرس. الأدمن مش ظاهر في الاختيارات وبيدخل من
/// بوابة المدرس بنفس إيميله وكلمة سره، والتوجيه بعد الدخول بيروح حسب
/// دوره الحقيقي.
///
/// الطالب يكتب كوده (٨ حروف) فيدخل على طول ويظهر اسمه؛ الكود هو
/// بيانات الدخول نفسها، فمفيش أي بيانات بتتكشف قبل ما الدخول ينجح،
/// والمحاولات الغلط المتكررة بتتقفل مؤقتًا في الواجهة.
typedef GoogleSignInCallback = Future<GoogleSignInOutcome?> Function();
typedef GoogleLinkCallback = Future<GoogleSignInOutcome> Function(
  GoogleAccountConflict conflict,
  String password,
);

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key, this.onGoogleSignIn, this.onGoogleLink});

  /// Injectable for widget tests; null uses the device Google account
  /// picker and the Firebase service.
  final GoogleSignInCallback? onGoogleSignIn;
  final GoogleLinkCallback? onGoogleLink;

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  _Gate _gate = _Gate.student;
  final _codeController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isSubmitting = false;
  String? _greetingName;
  String? _scanCode;
  int _scanIndex = -1;
  bool? _scanOk;
  int _shakeTick = 0;
  int _failedAttempts = 0;
  DateTime? _lockedUntil;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _codeController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  bool get _locked =>
      _lockedUntil != null && DateTime.now().isBefore(_lockedUntil!);

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [colors.page, colors.pageBottom],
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
                    const Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: ThemeToggleButton(),
                    ),
                    Align(
                      child: Container(
                        width: 92,
                        height: 92,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF2B2F6E), Color(0xFF171C42)],
                          ),
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: colors.gold.withValues(alpha: 0.45),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.28),
                              blurRadius: 28,
                              offset: const Offset(0, 14),
                            ),
                          ],
                        ),
                        child: const BorhanLogo(size: 62),
                      ),
                    ),
                    const UpdateBanner(),
                    const SizedBox(height: 14),
                    Text(
                      'أهلًا بيك في برهان',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'العلم له برهان',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.muted),
                    ),
                    const SizedBox(height: 22),
                    _GateSegmented(
                      gate: _gate,
                      onChanged: (gate) => setState(() => _gate = gate),
                    ),
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          child: _gate == _Gate.student
                              ? _studentGate(context)
                              : _teacherGate(context),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextButton(
                      onPressed: () => context.push('/privacy'),
                      child: const Text('سياسة الخصوصية'),
                    ),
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

  Widget _studentGate(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Column(
      key: const ValueKey('student'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_scanCode != null)
          _CodeScanView(
            code: _scanCode!,
            index: _scanIndex,
            ok: _scanOk,
            shakeTick: _shakeTick,
          )
        else
          TextField(
            controller: _codeController,
            textCapitalization: TextCapitalization.characters,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
            maxLength: 8,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: 3,
            ),
            decoration: const InputDecoration(
              labelText: 'كود الطالب',
              counterText: '',
              prefixIcon: Icon(Icons.confirmation_number_outlined),
            ),
            onChanged: _onCodeChanged,
            onSubmitted: (_) => _loginWithCode(),
          ),
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: _greetingName != null
              ? _GoldBurst(
                  child: Container(
                    key: const ValueKey('greeting'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: colors.success.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: colors.success.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: colors.success,
                          child: Text(
                            _greetingName!.characters.first,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _greetingName!,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'تم التعرف على حسابك',
                                style: TextStyle(
                                  color: colors.success,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.verified_rounded, color: colors.success),
                      ],
                    ),
                  ),
                )
              : Text(
                  _locked
                      ? 'محاولات كتير غلط، استنى شوية وحاول تاني.'
                      : 'اكتب الكود اللي مدرسك اداهولك وهنخش على طول.',
                  key: const ValueKey('hint'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.muted, fontSize: 13),
                ),
        ),
        const SizedBox(height: 14),
        AppButton.primary(
          onPressed: _isSubmitting || _locked ? null : _loginWithCode,
          label: _isSubmitting ? 'جارٍ الدخول...' : 'دخول',
          icon: Icons.login_rounded,
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => context.go('/student/register'),
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: const Text('إنشاء حساب جديد كطالب'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => context.go('/student/register-email'),
          icon: const Icon(Icons.alternate_email_rounded),
          label: const Text('إنشاء حساب بالإيميل'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          key: const Key('google-sign-in-button'),
          onPressed: _isSubmitting ? null : _loginWithGoogle,
          icon: Text(
            'G',
            style: TextStyle(
              color: colors.gold,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
          label: const Text('تسجيل بحساب جوجل'),
        ),
      ],
    );
  }

  Widget _teacherGate(BuildContext context) {
    return Column(
      key: const ValueKey('teacher'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          textDirection: TextDirection.ltr,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'البريد الإلكتروني',
            prefixIcon: Icon(Icons.mail_outline_rounded),
          ),
        ),
        const SizedBox(height: 12),
        AppPasswordField(
          controller: _passwordController,
          labelText: 'كلمة المرور',
          prefixIcon: Icons.lock_outline_rounded,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _loginTeacher(),
        ),
        const SizedBox(height: 16),
        AppButton.primary(
          onPressed: _isSubmitting ? null : _loginTeacher,
          label: _isSubmitting ? 'جارٍ تسجيل الدخول...' : 'دخول',
          icon: Icons.login_rounded,
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: () => context.push('/forgot-password'),
            child: const Text('نسيت كلمة المرور؟'),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: () => context.push(
              '/student/resend-verification',
              extra: _emailController.text.trim().isEmpty
                  ? null
                  : _emailController.text.trim(),
            ),
            child: const Text('لينك تفعيل الإيميل ما وصلش؟ إعادة إرسال'),
          ),
        ),
      ],
    );
  }

  void _onCodeChanged(String value) {
    // التعرف على الحساب بعد دوس «دخول» بس، مش أثناء الكتابة.
    setState(() => _greetingName = null);
  }

  Future<void> _loginWithCode() async {
    final code = _codeController.text.trim().toUpperCase();
    if (code.length != 8) {
      _showMessage('كود الطالب ٨ حروف، راجعه وكتبه كامل.');
      return;
    }
    if (_locked) {
      _showMessage('محاولات كتير غلط، استنى شوية وحاول تاني.');
      return;
    }
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    setState(() {
      _isSubmitting = true;
      _greetingName = null;
      _scanCode = code;
      _scanIndex = -1;
      _scanOk = null;
    });
    // الفحص البصري ماشي بالتوازي مع التحقق الحقيقي، والنتيجة
    // (ختم صح/احمرار) ما تظهرش إلا بعد رد التحقق نفسه.
    final auth = ref
        .read(authControllerProvider.notifier)
        .loginWithCode(code)
        .then<Object?>((_) => null)
        .catchError((Object e) => e);
    if (!reduceMotion) {
      await Future<void>.delayed(const Duration(milliseconds: 380));
      for (var i = 0; i < code.length; i++) {
        if (!mounted) return;
        setState(() => _scanIndex = i);
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    }
    final error = await auth;
    if (!mounted) return;
    if (error == null) {
      final user = ref.read(authControllerProvider);
      if (user == null) return;
      _failedAttempts = 0;
      setState(() {
        _scanOk = true;
        _scanIndex = code.length;
      });
      await Future<void>.delayed(
        Duration(milliseconds: reduceMotion ? 100 : 650),
      );
      if (!mounted) return;
      setState(() {
        _scanCode = null;
        _greetingName = user.name;
      });
      await Future<void>.delayed(
        Duration(milliseconds: reduceMotion ? 150 : 950),
      );
      await _goAfterLogin(user);
    } else {
      _failedAttempts++;
      if (_failedAttempts >= 5) {
        _lockedUntil = DateTime.now().add(const Duration(seconds: 60));
        _failedAttempts = 0;
      }
      setState(() {
        _scanOk = false;
        _shakeTick++;
      });
      await Future<void>.delayed(
        Duration(milliseconds: reduceMotion ? 100 : 700),
      );
      if (!mounted) return;
      setState(() => _scanCode = null);
      if (error is AppFailure) _showMessage(error.message);
    }
    if (mounted) setState(() => _isSubmitting = false);
  }

  Future<void> _loginTeacher() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (!email.contains('@') || password.isEmpty) {
      _showMessage('اكتب الإيميل وكلمة المرور للمتابعة.');
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      await ref.read(authControllerProvider.notifier).login(email, password);
      final user = ref.read(authControllerProvider);
      if (user != null) await _goAfterLogin(user);
    } on UnverifiedEmailFailure catch (failure) {
      // Not a dead end: the student lands on the resend screen with their
      // email already filled in, and can come straight back to login.
      _showMessage(failure.message);
      if (mounted) context.go('/student/resend-verification', extra: email);
    } on AppFailure catch (failure) {
      _showMessage(failure.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  /// Google is another door for students: pick the account on the phone,
  /// no password and no verification link. First time completes the
  /// activation code and data once; an email that already registered
  /// with a password links Google to that same account after proving
  /// the password, so nothing is duplicated or lost.
  Future<void> _loginWithGoogle() async {
    setState(() => _isSubmitting = true);
    try {
      final outcome = widget.onGoogleSignIn != null
          ? await widget.onGoogleSignIn!()
          : await _deviceGoogleSignIn();
      if (!mounted || outcome == null) return; // Picker cancelled.
      await _handleGoogleOutcome(outcome);
    } on StudentEmailAuthException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (_) {
      if (mounted) {
        _showMessage('تعذر الدخول بحساب جوجل. حاول تاني أو ادخل بإيميلك.');
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<GoogleSignInOutcome?> _deviceGoogleSignIn() async {
    final choice = await DeviceGoogleAccountPicker().pick();
    if (choice == null) return null;
    return ref.read(studentEmailAuthServiceProvider).signInWithGoogle(choice);
  }

  Future<void> _handleGoogleOutcome(GoogleSignInOutcome outcome) async {
    switch (outcome) {
      case GoogleSignedIn(:final user):
        ref.read(authControllerProvider.notifier).syncUser(user);
        await _goAfterLogin(user);
      case GoogleNeedsCompletion(:final email, :final displayName):
        if (mounted) {
          context.go(
            '/student/complete-google',
            extra: (email: email, name: displayName),
          );
        }
      case GoogleAccountConflict conflict:
        await _linkGoogleAccount(conflict);
    }
  }

  Future<void> _linkGoogleAccount(GoogleAccountConflict conflict) async {
    final password = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _LinkGoogleDialog(email: conflict.email),
    );
    if (!mounted || password == null || password.isEmpty) return;
    try {
      final outcome = widget.onGoogleLink != null
          ? await widget.onGoogleLink!(conflict, password)
          : await ref
                .read(studentEmailAuthServiceProvider)
                .linkGoogleWithPassword(
                  email: conflict.email,
                  password: password,
                  credential: conflict.credential,
                );
      if (!mounted) return;
      await _handleGoogleOutcome(outcome);
    } on StudentEmailAuthException catch (error) {
      if (mounted) _showMessage(error.message);
    }
  }

  /// After a daily sign-in, a student linked to more than one teacher
  /// chooses who is active today; one teacher goes straight to the
  /// dashboard. A failed lookup never blocks sign-in: the dashboard,
  /// with the last active teacher, is the fallback.
  Future<void> _goAfterLogin(AppUser user) async {
    if (user.role == UserRole.student) {
      try {
        final choices = await ref
            .read(studentEmailAuthServiceProvider)
            .teacherChoices();
        if (!mounted) return;
        if (decideTeacherEntry(choices) == TeacherEntryDecision.choose) {
          context.go('/student/choose-teacher');
          return;
        }
      } catch (_) {
        // Fall through to the dashboard.
      }
    }
    if (mounted) context.go(user.role.route);
  }

  void _showMessage(String message) => showAppMessage(context, message);
}

/// مفتاح منزلق أنيق طالب/مدرس: مؤشر بنفسجي بينزلق تحت الاختيار.
class _GateSegmented extends StatelessWidget {
  const _GateSegmented({required this.gate, required this.onChanged});

  final _Gate gate;
  final ValueChanged<_Gate> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: colors.inset,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.hairline),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            alignment: gate == _Gate.student
                ? AlignmentDirectional.centerStart
                : AlignmentDirectional.centerEnd,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              child: Container(
                height: 48,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF5B4DFF), Color(0xFF4030C9)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF4030C9).withValues(alpha: 0.4),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final (value, label) in [
                (_Gate.student, 'طالب'),
                (_Gate.teacher, 'مدرس'),
              ])
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => onChanged(value),
                    child: SizedBox(
                      height: 48,
                      child: Center(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: gate == value ? Colors.white : colors.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// فحص الكود: المستطيل يكبر، خط ليزر دهبي يمسح كل حرف، الحرف يتقلب،
/// وبعد نجاح التحقق الحقيقي كل حرف يتختم بصح؛ الغلط احمرار واهتزاز.
class _CodeScanView extends StatelessWidget {
  const _CodeScanView({
    required this.code,
    required this.index,
    required this.ok,
    required this.shakeTick,
  });

  final String code;
  final int index;
  final bool? ok;
  final int shakeTick;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    final cells = Row(
      textDirection: TextDirection.ltr,
      children: [
        for (var i = 0; i < code.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: _ScanCell(
              char: code[i],
              active: i == index && ok == null,
              stamped: ok == true,
              bad: ok == false,
            ),
          ),
        ],
      ],
    );
    return TweenAnimationBuilder<double>(
      key: ValueKey('shake-$shakeTick'),
      tween: Tween(begin: 0, end: ok == false ? 1 : 0),
      duration: const Duration(milliseconds: 450),
      builder: (context, value, child) => Transform.translate(
        offset: Offset(math.sin(value * math.pi * 4) * 7 * (1 - value), 0),
        child: child,
      ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
        decoration: BoxDecoration(
          color: colors.inset,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: ok == false
                ? colors.danger
                : colors.gold.withValues(alpha: 0.55),
            width: 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: (ok == false ? colors.danger : colors.gold).withValues(
                alpha: 0.25,
              ),
              blurRadius: 22,
            ),
          ],
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            cells,
            if (ok == null && index >= 0)
              Positioned.fill(
                child: AnimatedAlign(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                  alignment: Alignment(-1 + 2 * (index + 0.5) / code.length, 0),
                  child: Container(
                    width: 3,
                    height: 62,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Color(0xFFFFC53D),
                          Colors.transparent,
                        ],
                      ),
                      boxShadow: const [
                        BoxShadow(color: Color(0xFFFFC53D), blurRadius: 14),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ScanCell extends StatelessWidget {
  const _ScanCell({
    required this.char,
    required this.active,
    required this.stamped,
    required this.bad,
  });

  final String char;
  final bool active;
  final bool stamped;
  final bool bad;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: active || stamped ? 1 : 0),
      duration: const Duration(milliseconds: 300),
      builder: (context, value, child) {
        final flip = math.sin(value * math.pi) * 0.9;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.004)
            ..rotateY(flip)
            ..translateByDouble(0, -4 * value, 0, 1)
            ..scaleByDouble(1 + 0.07 * value, 1 + 0.07 * value, 1, 1),
          child: child,
        );
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: stamped
              ? colors.success.withValues(alpha: 0.18)
              : bad
              ? colors.danger.withValues(alpha: 0.16)
              : active
              ? colors.gold.withValues(alpha: 0.2)
              : colors.card,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: stamped
                ? colors.success
                : bad
                ? colors.danger
                : active
                ? colors.gold
                : colors.hairline,
          ),
        ),
        child: Text(
          stamped ? '✓' : char,
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w900,
            color: stamped
                ? colors.success
                : bad
                ? colors.danger
                : colors.ink,
          ),
        ),
      ),
    );
  }
}

/// انفجار دهبي صغير حوالين كارت الترحيب لحظة التعرف على الطالب.
class _GoldBurst extends StatelessWidget {
  const _GoldBurst({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          child!,
          for (var i = 0; i < 14; i++)
            Transform.translate(
              offset: Offset(
                math.cos(i * 2.4) * 130 * value,
                math.sin(i * 2.4) * 70 * value - 30 * value,
              ),
              child: Opacity(
                opacity: (1 - value).clamp(0, 1),
                child: Text(
                  '✦',
                  style: TextStyle(
                    color: const Color(0xFFFFC53D),
                    fontSize: 9 + (i % 4) * 3,
                  ),
                ),
              ),
            ),
        ],
      ),
      child: child,
    );
  }
}

/// Asks for the password of the account that already owns the email, so
/// Google links to that same student instead of duplicating them.
class _LinkGoogleDialog extends StatefulWidget {
  const _LinkGoogleDialog({required this.email});

  final String email;

  @override
  State<_LinkGoogleDialog> createState() => _LinkGoogleDialogState();
}

class _LinkGoogleDialogState extends State<_LinkGoogleDialog> {
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('الإيميل ده مسجل قبل كده'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${widget.email} مسجل بكلمة سر. اكتبها مرة واحدة وهنربط حساب جوجل بنفس حسابك واشتراكك ومدرسينك، من غير حساب جديد.',
          ),
          const SizedBox(height: 12),
          AppPasswordField(
            controller: _passwordController,
            labelText: 'كلمة السر',
            prefixIcon: Icons.lock_outline_rounded,
            textInputAction: TextInputAction.done,
            onSubmitted: (value) => Navigator.pop(context, value),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _passwordController.text),
          child: const Text('ربط حساب جوجل'),
        ),
      ],
    );
  }
}
