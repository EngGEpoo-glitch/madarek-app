import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/borhan_theme.dart';

import '../../data/student_email_auth_service.dart';

typedef StudentEmailRegisterCallback = Future<void> Function(
  StudentEmailRegistrationInput input,
);

typedef StudentGoogleCompleteCallback = Future<void> Function(
  StudentGoogleCompletionInput input,
);

const _countries = <({String code, String dial, String label})>[
  (code: 'EG', dial: '+20', label: 'مصر +20'),
  (code: 'SA', dial: '+966', label: 'السعودية +966'),
  (code: 'AE', dial: '+971', label: 'الإمارات +971'),
  (code: 'KW', dial: '+965', label: 'الكويت +965'),
  (code: 'QA', dial: '+974', label: 'قطر +974'),
  (code: 'JO', dial: '+962', label: 'الأردن +962'),
];

/// Student registration with a real email and password, linked to a teacher
/// by a one-time activation code. The existing code-only registration and
/// sign-in stay as they are; this page is an additional door.
///
/// Colours come from BorhanColors only, never from literals here, so
/// light and dark stay as designed.
class StudentEmailRegistrationPage extends StatefulWidget {
  const StudentEmailRegistrationPage({
    super.key,
    this.onRegister,
    this.googleEmail,
    this.googleName,
    this.onGoogleComplete,
  });

  /// Injectable for widget tests; null uses the Firebase service.
  final StudentEmailRegisterCallback? onRegister;

  /// Set when the student arrived through Google sign-in: the address is
  /// already proved, so the form asks only for the activation code, the
  /// student's data and the terms consent, once.
  final String? googleEmail;
  final String? googleName;
  final StudentGoogleCompleteCallback? onGoogleComplete;

  bool get isGoogleCompletion => googleEmail != null;

  @override
  State<StudentEmailRegistrationPage> createState() =>
      _StudentEmailRegistrationPageState();
}

class _StudentEmailRegistrationPageState
    extends State<StudentEmailRegistrationPage> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _studentPhone = TextEditingController();
  final _parentPhone = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.googleName != null) _name.text = widget.googleName!;
    if (widget.googleEmail != null) _email.text = widget.googleEmail!;
  }

  String _countryCode = 'EG';
  int _grade = 1;
  bool _termsAccepted = false;
  bool _busy = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _code.dispose();
    _studentPhone.dispose();
    _parentPhone.dispose();
    super.dispose();
  }

  String get _dial =>
      _countries.firstWhere((country) => country.code == _countryCode).dial;

  Future<void> _submit() async {
    final input = StudentEmailRegistrationInput(
      name: _name.text,
      email: _email.text,
      // Google proved the address; there is no password to validate.
      password: widget.isGoogleCompletion ? 'google-account' : _password.text,
      activationCode: _code.text,
      studentPhone: normalizePhone(_studentPhone.text, _dial),
      parentPhone: normalizePhone(_parentPhone.text, _dial),
      parentPhoneCountry: _countryCode,
      grade: _grade,
      termsAccepted: _termsAccepted,
    );
    final validationError = validateStudentEmailRegistration(input);
    if (validationError != null) {
      setState(() => _error = validationError);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.isGoogleCompletion) {
        final complete =
            widget.onGoogleComplete ??
            (completion) async {
              await StudentEmailAuthService().completeGoogleRegistration(
                completion,
              );
            };
        await complete(
          StudentGoogleCompletionInput(
            name: input.name,
            activationCode: input.activationCode,
            studentPhone: input.studentPhone,
            parentPhone: input.parentPhone,
            parentPhoneCountry: input.parentPhoneCountry,
            grade: input.grade,
            termsAccepted: input.termsAccepted,
          ),
        );
      } else {
        final register =
            widget.onRegister ?? StudentEmailAuthService().register;
        await register(input);
      }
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
        _error = 'تعذر إتمام التسجيل. حاول تاني.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isGoogleCompletion
              ? 'إكمال حسابك'
              : 'إنشاء حساب طالب بالإيميل',
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (_done) ...[
              Icon(
                Icons.mark_email_read_outlined,
                size: 56,
                color: colors.success,
              ),
              const SizedBox(height: 16),
              Text(
                widget.isGoogleCompletion
                    ? 'حسابك جاهز. ادخل على طول بحساب جوجل من غير باسورد.'
                    : 'بعتنا لينك تفعيل على إيميلك. افتح اللينك وبعدين ادخل بإيميلك وكلمة السر.',
                style: TextStyle(
                  color: colors.ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => context.go(
                  widget.isGoogleCompletion ? '/student' : '/login',
                ),
                child: Text(
                  widget.isGoogleCompletion
                      ? 'الدخول للوحة الطالب'
                      : 'الذهاب لتسجيل الدخول',
                ),
              ),
              if (!widget.isGoogleCompletion) ...[
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => context.go(
                    '/student/resend-verification',
                    extra: _email.text.trim(),
                  ),
                  child: const Text('اللينك ما وصلش؟ إعادة إرسال'),
                ),
              ],
            ] else ...[
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'الاسم بالكامل'),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              if (widget.isGoogleCompletion) ...[
                ListTile(
                  leading: Icon(Icons.verified_rounded, color: colors.success),
                  title: Text(widget.googleEmail!),
                  subtitle: const Text(
                    'حساب جوجل متأكد، من غير باسورد ولا لينك تفعيل.',
                  ),
                ),
                const SizedBox(height: 12),
              ] else ...[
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
                  decoration: const InputDecoration(
                    labelText: 'كلمة السر (8 على الأقل)',
                  ),
                  obscureText: true,
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _code,
                decoration: const InputDecoration(
                  labelText: 'كود التفعيل من مدرسك',
                  helperText: 'الكود بيتربط بحسابك مرة واحدة بس.',
                ),
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _countryCode,
                decoration: const InputDecoration(labelText: 'الدولة'),
                items: [
                  for (final country in _countries)
                    DropdownMenuItem(
                      value: country.code,
                      child: Text(country.label),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _countryCode = value);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _studentPhone,
                decoration: const InputDecoration(labelText: 'رقم تليفونك'),
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _parentPhone,
                decoration: const InputDecoration(
                  labelText: 'رقم ولي الأمر',
                  helperText: 'بيستخدم في تقارير ولي الأمر بس.',
                ),
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _grade,
                decoration: const InputDecoration(labelText: 'الصف الدراسي'),
                items: [
                  for (var grade = 1; grade <= 12; grade++)
                    DropdownMenuItem(value: grade, child: Text('الصف $grade')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _grade = value);
                },
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                key: const Key('terms-consent-checkbox'),
                value: _termsAccepted,
                onChanged: (value) =>
                    setState(() => _termsAccepted = value ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'أوافق على الشروط وسياسة الخصوصية، وعلى استخدام بياناتي (الاسم والتليفون ورقم ولي الأمر) لإدارة حسابي وتقارير ولي الأمر.',
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => context.push('/privacy'),
                  child: const Text('قراءة سياسة الخصوصية'),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: colors.danger)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('email-register-submit'),
                // No consent, no registration: the button stays disabled
                // and the rules refuse the write as well.
                onPressed: _termsAccepted && !_busy ? _submit : null,
                child: Text(_busy ? 'جاري إنشاء الحساب…' : 'إنشاء الحساب'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
