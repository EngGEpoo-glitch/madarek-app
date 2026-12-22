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

/// Chunk sizes for a limited admin, who may only generate a full batch of
/// codes, never a single one. Same 200 cap, but no chunk is ever size 1:
/// 201 becomes [199, 2], so the tail of a large request cannot quietly
/// become the single code the rules refuse. Throws below 2.
List<int> limitedCodeBatchSizes(int count, {int chunkSize = codeChunkSize}) {
  if (count < 2) {
    throw ArgumentError.value(
      count,
      'count',
      'الأدمن المحدود بيولّد باقة أكواد كاملة، كودين على الأقل',
    );
  }
  final sizes = <int>[];
  var remaining = count;
  while (remaining > 0) {
    if (remaining <= chunkSize) {
      sizes.add(remaining);
      break;
    }
    // Leave at least 2 for the next chunk instead of a single-code tail.
    final size = remaining - chunkSize == 1 ? chunkSize - 1 : chunkSize;
    sizes.add(size);
    remaining -= size;
  }
  return sizes;
}
