import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/features/auth/domain/login_credentials.dart';

/// After a renewal the student holds two codes: the new one and the original.
/// Both have to work, or renewing locks them out of their own account.
///
/// The original code is read from the renewal code's own document, because the
/// student document cannot be read before signing in.
void main() {
  test('the original code is the only candidate when it is what was typed', () {
    expect(
      loginPasswordCandidates(enteredCode: 'OLDCODE1', originalCode: 'OLDCODE1'),
      ['OLDCODE1'],
    );
  });

  test('a renewal code is tried first, then the original it carries', () {
    expect(
      loginPasswordCandidates(enteredCode: 'NEWCODE2', originalCode: 'OLDCODE1'),
      ['NEWCODE2', 'OLDCODE1'],
    );
  });

  test('a code document with no original code only tries what was typed', () {
    expect(
      loginPasswordCandidates(enteredCode: 'NEWCODE2', originalCode: null),
      ['NEWCODE2'],
    );
    expect(
      loginPasswordCandidates(enteredCode: 'NEWCODE2', originalCode: ''),
      ['NEWCODE2'],
    );
  });

  test('an empty entry falls back to the original code', () {
    expect(
      loginPasswordCandidates(enteredCode: '  ', originalCode: 'OLDCODE1'),
      ['OLDCODE1'],
    );
  });

  /// The two cases the security review asked for, run through the same loop the
  /// repository uses: the account's password is the code it was created with.
  group('signing in after a renewal', () {
    const activation = 'OLDCODE1';
    const renewal = 'NEWCODE2';

    String signIn(String entered) {
      // The code document as the renewal path writes it: its own code plus the
      // code the account was created with.
      final codeDocument = <String, dynamic>{
        'code': renewal,
        'studentId': 'sid-1',
        'studentActivationCode': activation,
      };
      for (final candidate in loginPasswordCandidates(
        enteredCode: entered,
        originalCode: codeDocument['studentActivationCode'] as String?,
      )) {
        if (candidate == activation) return candidate;
      }
      throw StateError('no candidate matched the account');
    }

    test('with the renewal code', () {
      expect(signIn(renewal), activation);
    });

    test('with the original code', () {
      expect(signIn(activation), activation);
    });
  });
}
