import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/features/student/domain/registration_validation.dart';

/// Each case is a registration the security rules would refuse, so the student
/// has to be told which field is wrong instead of reading that the code is
/// used.
void main() {
  String? check({
    String code = 'JAL6NZZL',
    String name = 'أحمد محمد',
    String parentPhone = '01001234567',
    String recoveryEmail = 'parent@example.com',
    int? grade = 3,
    List<int> allowedGrades = const [3],
  }) => registrationInputError(
    code: code,
    name: name,
    parentPhone: parentPhone,
    recoveryEmail: recoveryEmail,
    grade: grade,
    allowedGrades: allowedGrades,
  );

  test('a complete registration passes', () {
    expect(check(), isNull);
  });

  test('the code has to be eight characters, as the rules require', () {
    expect(check(code: 'ABC123'), contains('٨'));
    expect(check(code: 'JAL6NZZL9'), contains('٨'));
  });

  test('an empty name is refused', () {
    expect(check(name: '   '), contains('اسم الطالب'));
  });

  test('a short parent phone is refused before the write', () {
    // Four digits passes the old check and is refused by the rules with the
    // message that blames the code.
    expect(check(parentPhone: '0100'), contains('رقم ولي الأمر'));
  });

  test('a phone longer than twenty digits is refused', () {
    expect(check(parentPhone: '0' * 21), contains('رقم ولي الأمر'));
  });

  test('a malformed recovery email is refused', () {
    expect(check(recoveryEmail: 'parent@example'), contains('إيميل'));
    expect(check(recoveryEmail: 'parent example.com'), contains('إيميل'));
  });

  test('a missing grade is refused', () {
    expect(check(grade: null), contains('الصف'));
  });

  test('a grade the code does not cover is refused', () {
    // The case that was most likely behind the refusal: grade 12 on a code
    // that only covers grade 3.
    expect(check(grade: 12, allowedGrades: const [3]), contains('مش متاح'));
  });

  test('a code with no grades says so instead of offering all twelve', () {
    expect(check(grade: 12, allowedGrades: const []), contains('مش مربوط'));
  });
}
