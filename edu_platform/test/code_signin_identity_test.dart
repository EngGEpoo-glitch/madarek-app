import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/shared/models/student_account.dart';

/// Code sign-in is the only way a student gets in, and it has to keep working
/// after they prove a recovery address. The address that signs in is derived
/// from the student number alone - never from the personal address they gave -
/// so a verified email cannot lock a student out of their own account.
void main() {
  test('the sign-in address comes from the student number alone', () {
    expect(studentAuthEmail('new-student-id'), 'student_new-student-id@madarek.com');
    expect(studentAuthEmail('  new-student-id  '), 'student_new-student-id@madarek.com');
    // Nothing about an email enters the address: the same number always gives
    // the same address, whatever the student typed as their recovery address.
    expect(studentAuthEmail('sid-1'), studentAuthEmail('sid-1'));
  });

  test('the registration path never moves the account onto the personal address', () {
    // Firebase's verify-and-move would change the address code sign-in uses,
    // and a student who confirmed an email would then be unable to sign in with
    // their code. The rule is the absence of that call, so the absence is what
    // the test checks.
    final source = File(
      'lib/features/student/data/repositories/firestore_student_repository.dart',
    ).readAsStringSync();
    expect(source.contains('verifyBeforeUpdateEmail'), isFalse);
    expect(source.contains('.updateEmail('), isFalse);
  });
}
