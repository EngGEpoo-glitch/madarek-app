import '../../../shared/models/lecture.dart';

/// One screenful of a lecture list, plus what is needed to ask for the next one.
class LecturePage {
  const LecturePage({
    required this.items,
    required this.hasMore,
    this.nextCursor,
  });

  final List<Lecture> items;

  /// Whether another page exists. A list of exactly one page has no more.
  final bool hasMore;

  /// The last lecture of this page: the next page starts after it.
  final Lecture? nextCursor;

  static const empty = LecturePage(items: [], hasMore: false);

  /// Splits what a paged query returned into the page the screen shows and the
  /// answer to "is there more".
  ///
  /// The query asks for [limit] + 1 documents: the extra one is proof that a
  /// next page exists, and it is not shown. Asking for exactly [limit] and
  /// then guessing from its size would show a "load more" button that loads
  /// nothing, or hide one that is needed.
  factory LecturePage.from(List<Lecture> fetched, int limit) {
    if (fetched.length <= limit) {
      return LecturePage(items: List.unmodifiable(fetched), hasMore: false);
    }
    final items = fetched.take(limit).toList(growable: false);
    return LecturePage(
      items: List.unmodifiable(items),
      hasMore: true,
      nextCursor: items.last,
    );
  }
}
