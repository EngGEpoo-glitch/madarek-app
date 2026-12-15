import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failures.dart';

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
/// The queue the teacher is working through: the pages read so far, and whether
/// an older one is waiting.
class GradingQueueState {
  const GradingQueueState({
    required this.submissions,
    required this.hasMore,
    this.loadingMore = false,
  });

  final List<GradingSubmission> submissions;
  final bool hasMore;
  final bool loadingMore;
}

class GradingQueueNotifier extends AsyncNotifier<GradingQueueState> {
  String? _cursor;

  @override
  Future<GradingQueueState> build() async {
    _cursor = null;
    final page = await ref
        .watch(gradingRepositoryProvider)
        .getSubmissionsToGrade();
    _cursor = page.cursor;
    return GradingQueueState(
      submissions: page.submissions,
      hasMore: page.hasMore,
    );
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null || !current.hasMore || current.loadingMore) return;
    state = AsyncData(
      GradingQueueState(
        submissions: current.submissions,
        hasMore: current.hasMore,
        loadingMore: true,
      ),
    );
    try {
      final page = await ref
          .read(gradingRepositoryProvider)
          .getSubmissionsToGrade(cursor: _cursor);
      _cursor = page.cursor;
      state = AsyncData(
        GradingQueueState(
          submissions: [...current.submissions, ...page.submissions],
          hasMore: page.hasMore,
        ),
      );
    } on AppFailure {
      state = AsyncData(
        GradingQueueState(
          submissions: current.submissions,
          hasMore: current.hasMore,
        ),
      );
    }
  }
}

final gradingQueueProvider =
    AsyncNotifierProvider<GradingQueueNotifier, GradingQueueState>(
      GradingQueueNotifier.new,
    );

final submissionToGradeProvider =
    FutureProvider.family<GradingSubmission, String>(
      (ref, submissionId) =>
          ref.watch(gradingRepositoryProvider).getSubmission(submissionId),
    );
