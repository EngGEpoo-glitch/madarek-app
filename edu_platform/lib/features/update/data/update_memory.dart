import 'package:shared_preferences/shared_preferences.dart';

/// What the app remembers about the last update it tried.
///
/// A refused signature is the one update failure a student cannot retry: the
/// file is fine, but Android will not put a differently signed app over this
/// one, so the only way forward is to uninstall and install again. Remembering
/// it lets the sign-in screen say so once, on the next open, instead of leaving
/// the line inside a dialog the student may have already closed.
class UpdateMemory {
  UpdateMemory._();

  static const String signatureRefusedKey = 'borhan.update.signatureRefused';

  static Future<void> markSignatureRefused() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(signatureRefusedKey, true);
    } catch (_) {
      // No storage on this host: the dialog the student just saw carries the
      // same line, so nothing is lost.
    }
  }

  static Future<void> clearSignatureRefused() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(signatureRefusedKey);
    } catch (_) {
      // As above.
    }
  }

  static Future<bool> signatureRefused() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      return preferences.getBool(signatureRefusedKey) ?? false;
    } catch (_) {
      return false;
    }
  }
}
