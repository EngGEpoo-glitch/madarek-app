import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/honor_roll.dart';
import '../../domain/repositories/honor_roll_repository.dart';
import '../../data/repositories/firestore_honor_roll_repository.dart';
import '../../data/repositories/mock_honor_roll_repository.dart';

final honorRollRepositoryProvider = Provider<HonorRollRepository>((ref) {
  if (Firebase.apps.isEmpty) return MockHonorRollRepository();
  return FirestoreHonorRollRepository(
    auth: FirebaseAuth.instance,
    firestore: FirebaseFirestore.instance,
  );
});

/// The current instant, injected so a test can pin the month it looks at.
final honorRollClockProvider = Provider<DateTime Function()>(
  (ref) => () => DateTime.now().toUtc(),
);

/// The teacher's honor roll for the month it is right now in Cairo.
///
/// The month is read when the list loads, not when the app starts, so opening
/// the screen on the first of a month shows the new month.
final honorRollProvider = FutureProvider<HonorRoll>((ref) {
  final month = HonorRollMonth.forInstant(ref.watch(honorRollClockProvider)());
  return ref.watch(honorRollRepositoryProvider).getMonthlyHonorRoll(
    month: month,
  );
});
