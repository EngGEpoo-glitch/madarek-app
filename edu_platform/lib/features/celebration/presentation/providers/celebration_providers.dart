import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/celebration_seen_store.dart';

/// Where the app remembers which full marks it has already celebrated.
///
/// Device storage, not Firestore: the celebration is a moment on this phone,
/// and nothing about it is worth a rules change or a write.
final celebrationSeenStoreProvider = Provider<CelebrationSeenStore>(
  (ref) => FileCelebrationSeenStore(),
);
