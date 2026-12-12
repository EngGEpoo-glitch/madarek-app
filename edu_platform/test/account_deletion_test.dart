// The deletion has one safety property worth a test at the layer that runs it:
// a wrong password must delete nothing. The screen tests only prove the button
// is shut; they would stay green if the order of the calls were wrong, which is
// exactly the bug this screen shipped with.
import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/core/error/failures.dart';
import 'package:madarek/features/account/data/account_deletion_repository.dart';

class _Recorder implements AccountDeletionSteps {
  _Recorder({this.failAt});

  final String? failAt;
  final calls = <String>[];

  void _maybeFail(String step) {
    if (failAt == step) throw AppFailure('$step failed');
  }

  @override
  Future<void> reauthenticate(String password) async {
    calls.add('reauthenticate');
    _maybeFail('reauthenticate');
  }

  @override
  Future<void> deleteRecords() async {
    calls.add('deleteRecords');
    _maybeFail('deleteRecords');
  }

  @override
  Future<void> deleteSignIn() async {
    calls.add('deleteSignIn');
    _maybeFail('deleteSignIn');
  }
}

void main() {
  test('a wrong password deletes nothing', () async {
    final steps = _Recorder(failAt: 'reauthenticate');

    await expectLater(
      AccountDeletion(steps).run(password: 'wrong'),
      throwsA(isA<AppFailure>()),
    );

    expect(steps.calls, ['reauthenticate']);
    expect(steps.calls, isNot(contains('deleteRecords')));
    expect(steps.calls, isNot(contains('deleteSignIn')));
  });

  test('an empty password never reaches the account', () async {
    final steps = _Recorder();

    await expectLater(
      AccountDeletion(steps).run(password: ''),
      throwsA(isA<AppFailure>()),
    );

    expect(steps.calls, isEmpty);
  });

  test('a failed data delete leaves the sign-in alone', () async {
    final steps = _Recorder(failAt: 'deleteRecords');

    await expectLater(
      AccountDeletion(steps).run(password: 'CODE1234'),
      throwsA(isA<AppFailure>()),
    );

    expect(steps.calls, ['reauthenticate', 'deleteRecords']);
  });

  test('the order is password, then records, then the sign-in', () async {
    final steps = _Recorder();

    await AccountDeletion(steps).run(password: 'CODE1234');

    expect(steps.calls, ['reauthenticate', 'deleteRecords', 'deleteSignIn']);
  });
}
