import 'dart:async';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

/// Where a crash goes. The app talks to this, not to Crashlytics, so the wiring
/// can be tested without a Firebase project and a phone.
abstract class CrashReporter {
  Future<void> record(
    Object error,
    StackTrace stack, {
    required bool fatal,
    String? reason,
  });
}

/// The real one: Firebase Crashlytics.
class CrashlyticsReporter implements CrashReporter {
  const CrashlyticsReporter();

  /// Collection stays off in debug builds, so a developer's test crash never
  /// lands in the same list as a student's real one. Release builds collect.
  Future<void> start() async {
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
      !kDebugMode,
    );
  }

  @override
  Future<void> record(
    Object error,
    StackTrace stack, {
    required bool fatal,
    String? reason,
  }) async {
    // A reporting failure must never become a second crash, so this is
    // deliberately fire-and-forget.
    unawaited(
      FirebaseCrashlytics.instance.recordError(
        error,
        stack,
        reason: reason,
        fatal: fatal,
      ),
    );
  }
}

/// A reporter that forgets everything: for tests, and for a build with no
/// Firebase at all.
class SilentCrashReporter implements CrashReporter {
  const SilentCrashReporter();

  @override
  Future<void> record(
    Object error,
    StackTrace stack, {
    required bool fatal,
    String? reason,
  }) async {}
}

/// Sends every error the app can see to [reporter]: a failed frame, and an
/// uncaught error in the platform dispatcher.
///
/// [present] defaults to Flutter's own handler, so the red screen in debug and
/// the console line in release stay exactly as they were.
void installCrashReporting(
  CrashReporter reporter, {
  void Function(FlutterErrorDetails details)? present,
}) {
  FlutterError.onError = (details) {
    reporter.record(
      details.exception,
      details.stack ?? StackTrace.current,
      fatal: false,
      reason: details.library,
    );
    (present ?? FlutterError.presentError)(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    reporter.record(error, stack, fatal: true, reason: 'platform');
    return true;
  };
}
