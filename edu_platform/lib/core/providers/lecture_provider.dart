import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/lecture/domain/lecture_page.dart';
import '../../shared/models/lecture.dart';
import 'repository_providers.dart';

/// Every lecture the account can see, in one read. Still used where the whole
/// list is needed at once (the lecture editor picks a lecture from it).
final lecturesProvider = FutureProvider<List<Lecture>>((ref) async {
  final result = await ref.watch(lectureRepositoryProvider).getLectures();
  return result.fold(
    onSuccess: (lectures) => lectures,
    onFailure: (failure) => throw failure,
  );
});

/// The lecture list a dashboard shows: one page at a time, with a way to ask
/// for the next one.
///
/// The repository decides whether that is a real page or the whole list in one
/// go, so the screen does not change when the paged query switches on.
class LectureListNotifier extends AsyncNotifier<LecturePage> {
  static const pageSize = 20;

  @override
  Future<LecturePage> build() async {
    final result = await ref
        .watch(lectureRepositoryProvider)
        .getLecturePage(limit: pageSize);
    return result.fold(
      onSuccess: (page) => page,
      onFailure: (failure) => throw failure,
    );
  }

  /// Appends the next page. A no-op when there is none, when one is already on
  /// its way, or when the first page has not arrived.
  Future<void> loadMore() async {
    final current = state.asData?.value;
    final cursor = current?.nextCursor;
    if (current == null || !current.hasMore || cursor == null) return;
    if (state.isLoading) return;
    final result = await ref
        .read(lectureRepositoryProvider)
        .getLecturePage(after: cursor, limit: pageSize);
    result.fold(
      onSuccess: (next) {
        state = AsyncData(
          LecturePage(
            items: List.unmodifiable([...current.items, ...next.items]),
            hasMore: next.hasMore,
            nextCursor: next.nextCursor,
          ),
        );
      },
      // A failed page keeps what is already on screen: losing the list the
      // teacher is reading because page two failed is worse than a short list.
      onFailure: (_) {},
    );
  }
}

final lectureListProvider =
    AsyncNotifierProvider<LectureListNotifier, LecturePage>(
      LectureListNotifier.new,
    );
