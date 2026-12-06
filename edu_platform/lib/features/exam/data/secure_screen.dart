import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Turns the operating system's screen protection on while an exam is open.
///
/// On Android this sets `FLAG_SECURE` on the window, which is what stops
/// screenshots and screen recording and blanks the app in the recent-apps
/// preview. Other platforms have nothing to set, so the call is a no-op there.
abstract class SecureScreen {
  Future<void> setEnabled(bool enabled);
}

class PlatformSecureScreen implements SecureScreen {
  const PlatformSecureScreen();

  static const MethodChannel channel = MethodChannel('madarek/secure_screen');

  @override
  Future<void> setEnabled(bool enabled) async {
    try {
      await channel.invokeMethod<void>('setEnabled', {'enabled': enabled});
    } on MissingPluginException {
      // A build without the platform side (desktop, tests) still runs.
    } on PlatformException {
      // Screen protection is a safeguard, not part of handing in the answers,
      // so a failure here must never interrupt the exam.
    }
  }
}

/// Does nothing. Used by tests and by platforms without the flag.
class NoopSecureScreen implements SecureScreen {
  const NoopSecureScreen();

  @override
  Future<void> setEnabled(bool enabled) async {}
}

final secureScreenProvider = Provider<SecureScreen>(
  (ref) => const PlatformSecureScreen(),
);
