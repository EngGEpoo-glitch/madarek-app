import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The student's own light/dark choice, remembered on the phone.
///
/// Light is the default Yousef approved; the toggle in the account sheet (and
/// on the login screen) flips it, and the choice survives restarts. The
/// system setting is deliberately not followed: what the student picked in
/// the app is what the app shows.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _key = 'borhan_theme_mode';

  @override
  ThemeMode build() {
    _restore();
    return ThemeMode.light;
  }

  Future<void> _restore() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (preferences.getString(_key) == 'dark') {
        state = ThemeMode.dark;
      }
    } catch (_) {
      // A phone that cannot read its preferences still opens in light mode.
    }
  }

  Future<void> toggle() async {
    final next = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    state = next;
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(
        _key,
        next == ThemeMode.dark ? 'dark' : 'light',
      );
    } catch (_) {
      // The flip still applies for this session.
    }
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);
