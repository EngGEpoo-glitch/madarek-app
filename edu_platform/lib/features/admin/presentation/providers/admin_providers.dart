import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/firestore_admin_repository.dart';
import '../../data/repositories/mock_admin_repository.dart';
import '../../domain/models/admin_stats.dart';
import '../../domain/models/subscription_package.dart';
import '../../domain/models/teacher_profile.dart';
import '../../domain/repositories/admin_repository.dart';

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  if (Firebase.apps.isEmpty) return MockAdminRepository();
  return FirestoreAdminRepository(
    firestore: FirebaseFirestore.instance,
    auth: FirebaseAuth.instance,
  );
});

final adminStatsProvider = FutureProvider<AdminStats>(
  (ref) => ref.watch(adminRepositoryProvider).getStats(),
);

final teachersProvider = FutureProvider<List<TeacherProfile>>(
  (ref) => ref.watch(adminRepositoryProvider).getTeachers(),
);

final packagesProvider = FutureProvider<List<SubscriptionPackage>>(
  (ref) => ref.watch(adminRepositoryProvider).getPackages(),
);
