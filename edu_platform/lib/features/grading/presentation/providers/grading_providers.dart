import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/models/grading_submission.dart';
import '../../data/repositories/firestore_grading_repository.dart';
import '../../data/repositories/mock_grading_repository.dart';
import '../../domain/repositories/grading_repository.dart';

final gradingRepositoryProvider = Provider<GradingRepository>((ref) {
  if (Firebase.apps.isEmpty) return MockGradingRepository();
  return FirestoreGradingRepository(
    auth: FirebaseAuth.instance,
    firestore: FirebaseFirestore.instance,
  );
});

/// Every submission this teacher has to look at, waiting ones first.
final gradingQueueProvider = FutureProvider<List<GradingSubmission>>(
  (ref) => ref.watch(gradingRepositoryProvider).getSubmissionsToGrade(),
);

final submissionToGradeProvider =
    FutureProvider.family<GradingSubmission, String>(
      (ref, submissionId) =>
          ref.watch(gradingRepositoryProvider).getSubmission(submissionId),
    );
