import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One phone notification the first time a new build is opened, so an
/// in-app update lands with a hello instead of silence. No server, no cost:
/// the phone shows it itself. Android 13+ asks the user for permission
/// first; a refusal just means no notification, never a blocked app.
Future<void> showWelcomeNotificationOncePerBuild() async {
  try {
    final info = await PackageInfo.fromPlatform();
    final prefs = await SharedPreferences.getInstance();
    const key = 'welcome_notification_build';
    if (prefs.getString(key) == info.buildNumber) return;
    await const MethodChannel(
      'madarek/welcome_notification',
    ).invokeMethod<void>('showWelcome', {
      'title': 'برهان',
      'body': 'أهلاً بكم في تطبيقنا المتواضع برهان، يوسف الـCEO بيحييكم',
    });
    await prefs.setString(key, info.buildNumber);
  } catch (_) {
    // A welcome that fails must never keep the app from opening.
  }
}
