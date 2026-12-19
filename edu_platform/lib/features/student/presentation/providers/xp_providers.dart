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

/// The student's XP, read once and then kept current locally: a new award
/// adds its points in memory instead of invalidating the provider and
/// re-reading every award document after each lecture or hand-in.
class StudentXpNotifier extends AsyncNotifier<XpSummary> {
  @override
  Future<XpSummary> build() => ref.watch(xpRepositoryProvider).getStudentXp();

  /// Adds an award that just landed, without a re-read.
  void recordAward(XpAward award) {
    final current = state.asData?.value;
    if (current == null) return;
    state = AsyncData(
      XpSummary(
        total: current.total + award.points,
        lectureAwards:
            current.lectureAwards + (award.source == XpSource.lecture ? 1 : 0),
        quizAwards:
            current.quizAwards + (award.source == XpSource.quiz ? 1 : 0),
      ),
    );
  }
}

final studentXpProvider = AsyncNotifierProvider<StudentXpNotifier, XpSummary>(
  StudentXpNotifier.new,
);
