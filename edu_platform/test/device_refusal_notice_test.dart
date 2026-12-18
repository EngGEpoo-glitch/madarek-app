import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/core/device/device_binding.dart';

/// A student refused because the phone changed is the one case inside the app
/// that can follow a reinstall, and a reinstall is what a new signing key
/// forces. That case carries the "install the new version" line; nothing else
/// does, so a healthy sign-in is never told its copy is old.
void main() {
  test('a refused phone is told to reinstall, and a normal failure is not', () {
    final notice = deviceRefusalNotice();
    expect(notice, contains(deviceRefusedMessage));
    expect(notice, contains('احذف'));
    expect(notice, contains('ثبّت النسخة الجديدة'));
    // The refusal alone stays what other screens and messages use.
    expect(deviceRefusedMessage.contains('احذف'), isFalse);
  });
}
