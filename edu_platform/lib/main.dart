import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/errors/crash_reporter.dart';
import 'core/notifications/welcome_notification.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // A student who says "مش شغال" is the only report we get otherwise, and it
  // arrives with nothing attached. This sends the error, the stack and the
  // build to Crashlytics instead, and stays out of the way when it fails.
  const reporter = CrashlyticsReporter();
  installCrashReporting(reporter);
  // Enabling collection must not hold the first frame: the handlers above
  // are already installed, and this finishes alongside startup.
  unawaited(reporter.start());

  runApp(const ProviderScope(child: MadarekApp()));
  showWelcomeNotificationOncePerBuild();
}
