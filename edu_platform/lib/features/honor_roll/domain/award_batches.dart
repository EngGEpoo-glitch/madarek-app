/// Runs [run] over every item, but only [batchSize] of them at a time.
///
/// The honour roll needs one query per student, and firing all of them at once
/// with Future.wait means a teacher with five hundred students opens five
/// hundred requests in one burst: the client's connection pool, the emulator
/// and the project's per-client limits all feel it, and one slow request holds
/// the whole list. Batching keeps the peak bounded and the order of the result
/// the same as the order of [items].
Future<List<T>> inBatches<S, T>(
  List<S> items,
  int batchSize,
  Future<T> Function(S item) run,
) async {
  if (batchSize < 1) throw ArgumentError.value(batchSize, 'batchSize');
  final results = <T>[];
  for (var start = 0; start < items.length; start += batchSize) {
    final end = start + batchSize > items.length
        ? items.length
        : start + batchSize;
    final batch = items.sublist(start, end);
    results.addAll(await Future.wait(batch.map(run)));
  }
  return results;
}
