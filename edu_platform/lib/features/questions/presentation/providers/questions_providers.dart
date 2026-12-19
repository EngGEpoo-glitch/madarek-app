import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/paged_result.dart';
import '../../data/firestore_questions_repository.dart';
import '../../domain/models/student_question.dart';
import '../../domain/repositories/questions_repository.dart';

final questionsRepositoryProvider = Provider<QuestionsRepository>((ref) {
  if (Firebase.apps.isEmpty) {
    throw StateError('Firebase is not initialised in this test.');
  }
  return FirestoreQuestionsRepository(
    auth: FirebaseAuth.instance,
    firestore: FirebaseFirestore.instance,
  );
});

/// Questions the signed-in teacher has to answer, plus the ones answered.
final teacherQuestionsProvider = FutureProvider<List<StudentQuestion>>(
  (ref) => ref.watch(questionsRepositoryProvider).teacherQuestions(),
);

/// The same list, one page at a time, for the inbox screen.
///
/// The repository decides whether that is a real page or the whole list in one
/// go, so the screen does not change when the paged query switches on.
class TeacherQuestionsNotifier
    extends AsyncNotifier<PagedResult<StudentQuestion>> {
  static const pageSize = 20;

  @override
  Future<PagedResult<StudentQuestion>> build() async {
    return ref
        .watch(questionsRepositoryProvider)
        .teacherQuestionsPage(limit: pageSize);
  }

  /// Appends the next page. A no-op when there is none or one is in flight.
  Future<void> loadMore() async {
    final current = state.asData?.value;
    final cursor = current?.nextCursor;
    if (current == null || !current.hasMore || cursor == null) return;
    if (state.isLoading) return;
    final next = await ref
        .read(questionsRepositoryProvider)
        .teacherQuestionsPage(after: cursor, limit: pageSize);
    state = AsyncData(
      PagedResult<StudentQuestion>(
        items: List.unmodifiable([...current.items, ...next.items]),
        hasMore: next.hasMore,
        nextCursor: next.nextCursor,
      ),
    );
  }
}

final teacherQuestionPageProvider =
    AsyncNotifierProvider<TeacherQuestionsNotifier, PagedResult<StudentQuestion>>(
      TeacherQuestionsNotifier.new,
    );
