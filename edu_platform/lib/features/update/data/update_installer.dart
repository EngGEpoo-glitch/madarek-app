import 'package:flutter/services.dart';

/// A refusal from the Android side that the student has to read.
class ApkInstallException implements Exception {
  const ApkInstallException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The Android half of installing an update the app downloaded itself: whether
/// this phone allows it at all, the settings screen that grants it, and handing
/// the file to the system installer through a FileProvider.
///
/// Nothing here installs silently. Android shows its own install screen and the
/// student taps there; this class only opens it.
class ApkInstaller {
  const ApkInstaller();

  static const _channel = MethodChannel('madarek/apk_install');

  /// Android 8 and later asks per app, and the answer starts as "no", so the
  /// flow has to ask before it downloads anything.
  Future<bool> canInstall() async {
    try {
      return await _channel.invokeMethod<bool>('canInstallPackages') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> openInstallPermissionSettings() async {
    try {
      await _channel.invokeMethod<void>('openInstallPermissionSettings');
    } on PlatformException {
      // Nothing to do: the student can still open the settings by hand.
    } on MissingPluginException {
      // Same.
    }
  }

  Future<void> install(String path) async {
    try {
      await _channel.invokeMethod<void>('installApk', {'path': path});
    } on PlatformException catch (error) {
      throw ApkInstallException(
        error.message ?? 'تعذر فتح شاشة التثبيت. جرّب تاني.',
      );
    } on MissingPluginException {
      throw const ApkInstallException(
        'التثبيت من جوه التطبيق مش متاح على النسخة دي.',
      );
    }
  }
}
