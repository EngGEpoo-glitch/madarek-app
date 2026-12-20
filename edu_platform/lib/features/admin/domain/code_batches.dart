/// How a code-generation request is split for Firestore.
///
/// Yousef's rule: the admin chooses any count from 1 upward — no preset
/// 50 and no ceiling. Firestore transactions cap how many documents one
/// commit may write, so a large request is written in chunks of
/// [codeChunkSize]; the total is whatever the admin asked for.
const int codeChunkSize = 200;

/// The chunk sizes for [count] codes, e.g. 450 → [200, 200, 50].
/// Throws [ArgumentError] below 1: there is no automatic count.
List<int> codeBatchSizes(int count, {int chunkSize = codeChunkSize}) {
  if (count < 1) {
    throw ArgumentError.value(
      count,
      'count',
      'عدد الأكواد لازم يكون ١ على الأقل',
    );
  }
  final sizes = <int>[];
  var remaining = count;
  while (remaining > 0) {
    final size = remaining > chunkSize ? chunkSize : remaining;
    sizes.add(size);
    remaining -= size;
  }
  return sizes;
}
