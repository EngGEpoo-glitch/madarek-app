/// Loads one value per id, a bounded number of them at a time.
///
/// The grading queue used to read one quiz and one student per submission and
/// await them one after another, so a teacher with fifty submissions waited on
/// fifty round trips before the screen could appear. Reading the same
/// documents a batch at a time overlaps those round trips without changing
/// which documents are read or what the screen shows.
///
/// Ids are de-duplicated, so a document shared by many submissions is read
/// once. A failure from [load] stops the whole load: the callers here treat a
/// failed read as "unknown", which is the state they already handle.
Future<Map<String, T>> loadEach<T>(
  Iterable<String> ids,
  Future<T> Function(String id) load, {
  int batchSize = 20,
}) async {
  if (batchSize < 1) {
    throw ArgumentError.value(batchSize, 'batchSize', 'must be at least 1');
  }
  final unique = ids.toSet().toList(growable: false);
  final loaded = <String, T>{};
  for (var start = 0; start < unique.length; start += batchSize) {
    final end = start + batchSize < unique.length
        ? start + batchSize
        : unique.length;
    final batch = unique.sublist(start, end);
    final results = await Future.wait(
      batch.map((id) async => MapEntry(id, await load(id))),
    );
    for (final result in results) {
      loaded[result.key] = result.value;
    }
  }
  return loaded;
}
