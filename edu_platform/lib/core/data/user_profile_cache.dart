import 'package:cloud_firestore/cloud_firestore.dart';

/// Reads the signed-in user's own profile document once and keeps it for the
/// session.
///
/// Almost every repository call starts by reading `users/{uid}` to learn the
/// caller's role, student id or name. That is one extra round trip per screen
/// and several per lecture list, for an answer that cannot change inside a
/// session except by an administrator. So it is read once and reused, and
/// logging out clears it.
class UserProfileCache {
  UserProfileCache({this.read});

  final Future<Map<String, dynamic>> Function(String uid)? read;
  final Map<String, Map<String, dynamic>> _profiles = {};
  final Map<String, Future<Map<String, dynamic>>> _inFlight = {};

  /// How many reads actually reached the database. For tests.
  int reads = 0;

  Future<Map<String, dynamic>> profileFor(
    FirebaseFirestore? firestore,
    String uid,
  ) {
    final cached = _profiles[uid];
    if (cached != null) return Future.value(cached);

    // Two screens opening at once must not both pay for the same read.
    final pending = _inFlight[uid];
    if (pending != null) return pending;

    final future = _load(firestore, uid);
    _inFlight[uid] = future;
    return future;
  }

  Future<Map<String, dynamic>> _load(
    FirebaseFirestore? firestore,
    String uid,
  ) async {
    reads++;
    try {
      final reader = read;
      final data = reader != null
          ? await reader(uid)
          : (await firestore!.collection('users').doc(uid).get()).data() ??
                const <String, dynamic>{};
      _profiles[uid] = data;
      return data;
    } finally {
      _inFlight.remove(uid);
    }
  }

  void clear() {
    _profiles.clear();
    _inFlight.clear();
  }
}

/// The cache the app reads through. Logging out clears it.
final userProfileCache = UserProfileCache();
