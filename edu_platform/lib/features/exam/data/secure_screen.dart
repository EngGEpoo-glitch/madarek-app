import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Turns the operating system's screen protection on while a protected
/// screen is open: the lecture video and the quiz. Nowhere else.
///
/// On Android this sets `FLAG_SECURE` on the window, which is what stops
/// screenshots and screen recording and blanks the app in the recent-apps
/// preview. Other platforms have nothing to set, so the call is a no-op there.
/// It cannot stop a second phone photographing the screen; nothing can.
abstract class SecureScreen {
  Future<void> setEnabled(bool enabled);
}

class PlatformSecureScreen implements SecureScreen {
  const PlatformSecureScreen();

  static const MethodChannel channel = MethodChannel('madarek/secure_screen');

  /// How many protected screens are open right now. The flag is one window
  /// flag shared by the whole app, but protected screens can overlap — a
  /// quiz opened over a video, the video's fullscreen route — and the one
  /// that leaves first must not clear the flag from under the other. So
  /// holders are counted: the flag goes on with the first holder and off
  /// only when the last one leaves. Callers must balance their calls, which
  /// the scope and guard widgets do from initState/dispose.
  static int _holders = 0;

  @override
  Future<void> setEnabled(bool enabled) async {
    if (enabled) {
      _holders++;
      if (_holders > 1) return;
    } else {
      if (_holders > 0) _holders--;
      if (_holders > 0) return;
    }
    try {
      await channel.invokeMethod<void>('setEnabled', {'enabled': enabled});
    } on MissingPluginException {
      // A build without the platform side (desktop, tests) still runs.
    } on PlatformException {
      // Screen protection is a safeguard, not part of watching the lecture
      // or handing in the answers, so a failure here must never interrupt
      // either.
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
