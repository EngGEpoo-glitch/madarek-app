import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/models/xp_award.dart';
import '../../data/repositories/firestore_xp_repository.dart';
import '../../data/repositories/mock_xp_repository.dart';
import '../../domain/repositories/xp_repository.dart';

final xpRepositoryProvider = Provider<XpRepository>((ref) {
  if (Firebase.apps.isEmpty) return MockXpRepository();
  return FirestoreXpRepository(
    auth: FirebaseAuth.instance,
    firestore: FirebaseFirestore.instance,
  );
});

final studentXpProvider = FutureProvider<XpSummary>(
  (ref) => ref.watch(xpRepositoryProvider).getStudentXp(),
);
