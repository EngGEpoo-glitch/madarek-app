/// The checks the server makes on a student registration, made on the phone
/// first.
///
/// The security rules refuse a registration that breaks any of these, and a
/// refusal from the rules reaches the student as one flat message. Checking
/// here means the student is told what is actually wrong, and never reads "the
/// code is already used" when the real problem is a phone number that is too
/// short or a grade the code does not cover.
///
/// Every bound below is copied from `validStudentRegistration` in
/// `firestore.rules`; if that function changes, this one has to change with it.
library;

import '../../../shared/utils/phone_country.dart';

const int _maxNameLength = 120;
const int _codeLength = 8;

final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Returns the message to show, or null when the input would be accepted.
String? registrationInputError({
  required String code,
  required String name,
  required String parentPhone,
  required String recoveryEmail,
  required int? grade,
  required List<int> allowedGrades,
  String parentPhoneCountryIso = 'EG',
}) {
  final normalizedCode = code.trim();
  if (normalizedCode.length != _codeLength) {
    return 'كود التفعيل لازم يكون ٨ حروف. راجع الكود اللي كتبته.';
  }

  final normalizedName = name.trim();
  if (normalizedName.isEmpty) {
    return 'اكتب اسم الطالب.';
  }
  if (normalizedName.length > _maxNameLength) {
    return 'اسم الطالب أطول من المسموح.';
  }

  // The parent number has to be a real number for the chosen country: Egypt
  // is eleven digits, and ten is refused here and in the rules alike.
  final phoneError = parentPhoneError(
    parentPhone,
    phoneCountryByIso(parentPhoneCountryIso),
  );
  if (phoneError != null) return phoneError;

  final normalizedEmail = recoveryEmail.trim();
  if (normalizedEmail.length < 5 ||
      normalizedEmail.length > 120 ||
      !_emailPattern.hasMatch(normalizedEmail)) {
    return 'إيميل الاستعادة مش مكتوب صح. اكتبه زي example@gmail.com.';
  }

  if (grade == null || grade < 1 || grade > 12) {
    return 'اختر الصف الدراسي.';
  }

  // A code with no grades can never be accepted by the rules: the grade has to
  // be one of the code's own. Say so instead of letting the student try.
  if (allowedGrades.isEmpty) {
    return 'الكود ده مش مربوط بأي صف. كلم مدرسك يعملك كود جديد.';
  }
  if (!allowedGrades.contains(grade)) {
    return 'الصف اللي اخترته مش متاح على الكود ده. اختر صف من القائمة اللي ظاهرة، أو كلم مدرسك.';
  }

  return null;
}
