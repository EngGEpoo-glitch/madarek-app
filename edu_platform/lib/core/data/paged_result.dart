/// One screenful of a list, plus what is needed to ask for the next one.
class PagedResult<T> {
  const PagedResult({
    required this.items,
    required this.hasMore,
    this.nextCursor,
  });

  final List<T> items;

  /// Whether another page exists. A list of exactly one page has no more.
  final bool hasMore;

  /// The last item of this page: the next page starts after it.
  final T? nextCursor;
}

/// Splits what a paged query returned into the page a screen shows and the
/// answer to "is there more".
///
/// The query asks for one document more than the page holds: the extra one is
/// proof that a next page exists and is never shown. Asking for exactly the
/// page size and guessing from its length either shows a "load more" that loads
/// nothing or hides one that is needed.
PagedResult<T> pageOf<T>(List<T> fetched, int limit) {
  if (fetched.length <= limit) {
    return PagedResult<T>(items: List.unmodifiable(fetched), hasMore: false);
  }
  final items = fetched.take(limit).toList(growable: false);
  return PagedResult<T>(
    items: List.unmodifiable(items),
    hasMore: true,
    nextCursor: items.last,
  );
}
