import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/core/device/device_binding.dart';

/// Two different failures, two different answers.
///
/// A refused phone must NOT be told to reinstall: the device id lives in the
/// app's storage and does not survive a reinstall, so uninstalling would give
/// the student a new id and a new refusal, and they would have lost the app for
/// nothing. Only the teacher's reset gets them back in.
void main() {
  test('a refused phone gets the refusal and nothing about reinstalling', () {
    final notice = deviceRefusalNotice();
    expect(notice, deviceRefusedMessage);
    expect(notice.contains('احذف'), isFalse);
    expect(notice.contains('ثبّت'), isFalse);
  });

  test('the reinstall line exists for the refused-signature path', () {
    expect(legacyInstallHint, contains('احذفه وثبّت النسخة الجديدة'));
    expect(legacyInstallHint.contains('كلم مدرسك'), isFalse);
  });
}
