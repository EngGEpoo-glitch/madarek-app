import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'firebase_options.dart';

/// Whether this build talks to the local Firebase emulators instead of the real
/// project. It is off unless the build passes `--dart-define=USE_EMULATOR=true`,
/// so a normal build behaves exactly as before.
const useFirebaseEmulator = bool.fromEnvironment('USE_EMULATOR');

/// The machine running the emulators, as the Android emulator sees it.
/// `10.0.2.2` is the host from inside the emulator; on a desktop build the
/// emulators are on `localhost`, so pass `--dart-define=EMULATOR_HOST=...` then.
const emulatorHost = String.fromEnvironment(
  'EMULATOR_HOST',
  defaultValue: '10.0.2.2',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (useFirebaseEmulator) connectToFirebaseEmulators();
  runApp(const ProviderScope(child: MadarekApp()));
}

/// Points the default Firebase instances at the emulators.
///
/// Only the default app is redirected. Registration and teacher creation build a
/// second Firebase app to create the sign-in without dropping the current one,
/// and that second app is not redirected here: those two flows still reach the
/// real project unless the same calls are made on the secondary app. Do that
/// before trusting an emulator run of either flow.
void connectToFirebaseEmulators() {
  FirebaseAuth.instance.useAuthEmulator(emulatorHost, 9099);
  FirebaseFirestore.instance.useFirestoreEmulator(emulatorHost, 8080);
  try {
    FirebaseStorage.instance.useStorageEmulator(emulatorHost, 9199);
  } catch (_) {
    // A build without a storage bucket has nothing to point at the emulator;
    // every other service is still redirected.
  }
}
