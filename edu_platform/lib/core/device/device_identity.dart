import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// The id of this installation, kept on the phone.
///
/// A student's code is the only thing they hold, so the app ties the code to
/// one phone: the first phone that signs in with it records this id on the
/// student, and any other phone is refused until the teacher clears it.
///
/// The id is generated once and stored in shared preferences. It survives app
/// restarts and updates; it does not survive clearing the app's data or a
/// reinstall, which is why the teacher has a reset rather than the student
/// having a way around it.
class DeviceIdentity {
  DeviceIdentity._();

  static const String storageKey = 'borhan.deviceId';
  static const int _minLength = 12;

  static String? _cached;

  /// The id for this phone, created on first use.
  static Future<String> current() async {
    final cached = _cached;
    if (cached != null) return cached;
    try {
      final preferences = await SharedPreferences.getInstance();
      final stored = preferences.getString(storageKey);
      if (stored != null && stored.length >= _minLength) {
        _cached = stored;
        return stored;
      }
      final created = generate();
      await preferences.setString(storageKey, created);
      _cached = created;
      return created;
    } catch (_) {
      // Storage unavailable (a test host or a locked device): fall back to a
      // per-run id. The binding then holds for this run only, which is safer
      // than pretending the phone is bound when it was never recorded.
      final fallback = _cached ?? generate();
      _cached = fallback;
      return fallback;
    }
  }

  /// A random id, shaped like 32 hex characters.
  static String generate() {
    final random = Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < 32; i++) {
      buffer.write(random.nextInt(16).toRadixString(16));
    }
    return buffer.toString();
  }

  /// Test hook: forget the cached id.
  static void resetCache() => _cached = null;
}
