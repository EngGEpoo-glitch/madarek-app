import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_message.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/borhan_theme.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../shared/utils/phone_country.dart';
import '../../domain/registration_validation.dart';
import '../providers/student_providers.dart';

class StudentRegistrationPage extends ConsumerStatefulWidget {
  const StudentRegistrationPage({super.key});

  @override
  ConsumerState<StudentRegistrationPage> createState() =>
      _StudentRegistrationPageState();
}

class _StudentRegistrationPageState
    extends ConsumerState<StudentRegistrationPage> {
  final _codeController = TextEditingController();
  final _nameController = TextEditingController();
  final _parentPhoneController = TextEditingController();
  final _recoveryEmailController = TextEditingController();
  PhoneCountry _phoneCountry = phoneCountries.first;
  List<int> _allowedGrades = [];
  int? _selectedGrade;
  bool _isCheckingCode = false;
  bool _isRegistering = false;

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    _parentPhoneController.dispose();
    _recoveryEmailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إنشاء حساب طالب')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.school_rounded,
                        size: 46,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'ابدأ رحلتك في برهان',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'استخدم كود التفعيل الذي أعطاه لك مدرسك.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: BorhanColors.of(context).muted),
                      ),
                      const SizedBox(height: 22),
                      TextField(
                        controller: _codeController,
                        textCapitalization: TextCapitalization.characters,
                        onChanged: (_) => _clearVerifiedCode(),
                        decoration: const InputDecoration(
                          labelText: 'كود التفعيل',
                          prefixIcon: Icon(Icons.confirmation_number_outlined),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _isCheckingCode ? null : _verifyCode,
                        icon: _isCheckingCode
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.verified_outlined),
                        label: Text(
                          _isCheckingCode ? 'جارٍ التحقق...' : 'تحقق من الكود',
                        ),
                      ),
                      if (_allowedGrades.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        TextField(
                          controller: _nameController,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'اسم الطالب',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<PhoneCountry>(
                          initialValue: _phoneCountry,
                          decoration: const InputDecoration(
                            labelText: 'دولة رقم ولي الأمر',
                            prefixIcon: Icon(Icons.public_rounded),
                          ),
                          items: [
                            for (final country in phoneCountries)
                              DropdownMenuItem(
                                value: country,
                                child: Text(country.label),
                              ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _phoneCountry = value);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _parentPhoneController,
                          keyboardType: TextInputType.phone,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(
                            labelText: 'رقم هاتف ولي الأمر',
                            helperText:
                                'لازم يكون ${_phoneCountry.nationalLength} رقم'
                                '${_phoneCountry.example == null ? '' : '، زي ${_phoneCountry.example}'}',
                            prefixIcon: const Icon(Icons.phone_outlined),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _recoveryEmailController,
                          keyboardType: TextInputType.emailAddress,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(
                            labelText: 'إيميل للاستعادة (لك أو لولي الأمر)',
                            helperText: 'هنبعتلك رابط تحقق على الإيميل ده عشان نتأكد إنه بتاعك، وهو كمان اللي يلاقي حسابك لو الكود ضاع.',
                            prefixIcon: Icon(Icons.alternate_email_rounded),
                          ),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<int>(
                          initialValue: _selectedGrade,
                          decoration: const InputDecoration(
                            labelText: 'الصف الدراسي',
                            prefixIcon: Icon(Icons.menu_book_rounded),
                          ),
                          items: [
                            for (final grade in _allowedGrades)
                              DropdownMenuItem(
                                value: grade,
                                child: Text('الصف $grade'),
                              ),
                          ],
                          onChanged: (value) =>
                              setState(() => _selectedGrade = value),
                        ),
                        const SizedBox(height: 18),
                        AppButton.primary(
                          onPressed: _isRegistering ? null : _register,
                          icon: Icons.person_add_alt_1_rounded,
                          label: _isRegistering
                              ? 'جارٍ إنشاء الحساب...'
                              : 'إنشاء الحساب',
                        ),
                      ],
                      const SizedBox(height: 14),
                      TextButton(
                        onPressed: () => context.go('/login'),
                        child: const Text('لدي حساب بالفعل — تسجيل الدخول'),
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

  void _clearVerifiedCode() {
    if (_allowedGrades.isNotEmpty) {
      setState(() {
        _allowedGrades = [];
        _selectedGrade = null;
      });
    }
  }

  Future<void> _verifyCode() async {
    final code = _codeController.text.trim().toUpperCase();
    if (code.isEmpty) {
      _showMessage('أدخل كود التفعيل أولًا.');
      return;
    }

    setState(() => _isCheckingCode = true);
    try {
      final grades = await ref
          .read(studentRepositoryProvider)
          .getAllowedGradesForCode(code);
      if (!mounted) return;
      setState(() {
        _allowedGrades = grades;
        _selectedGrade = grades.length == 1 ? grades.single : null;
      });
    } on AppFailure catch (failure) {
      _showMessage(failure.message);
    } finally {
      if (mounted) setState(() => _isCheckingCode = false);
    }
  }

  Future<void> _register() async {
    final name = _nameController.text.trim();
    final parentPhone = _parentPhoneController.text.trim();
    final recoveryEmail = _recoveryEmailController.text.trim();
    final grade = _selectedGrade;
    // The same checks the server makes, so the message names the field that is
    // wrong instead of the code.
    final inputError = registrationInputError(
      code: _codeController.text,
      name: name,
      parentPhone: parentPhone,
      recoveryEmail: recoveryEmail,
      grade: grade,
      allowedGrades: _allowedGrades,
      parentPhoneCountryIso: _phoneCountry.iso,
    );
    if (inputError != null) {
      _showMessage(inputError);
      return;
    }

    setState(() => _isRegistering = true);
    try {
      await ref
          .read(studentRepositoryProvider)
          .register(
            code: _codeController.text,
            name: name,
            parentPhone: parentPhone,
            recoveryEmail: recoveryEmail,
            // The check above already refused a null grade.
            grade: grade!,
            parentPhoneCountryIso: _phoneCountry.iso,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'تم إنشاء حسابك. احفظ كودك: هو اللي هتدخل بيه تاني. وبعتنالك رابط تحقق على إيميلك، افتحه عشان توثّق حسابك.',
            ),
          ),
        );
      context.go('/student');
    } on AppFailure catch (failure) {
      _showMessage(failure.message);
    } finally {
      if (mounted) setState(() => _isRegistering = false);
    }
  }

  void _showMessage(String message) => showAppMessage(context, message);
}
