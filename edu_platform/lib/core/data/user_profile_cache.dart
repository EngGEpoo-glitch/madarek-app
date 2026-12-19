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
  UserProfileCache({this.read, this.collection = 'users'});

  /// Which collection the documents live in: `users` for profiles,
  /// `students` for the student record cache below.
  final String collection;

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
          : (await firestore!.collection(collection).doc(uid).get()).data() ??
                const <String, dynamic>{};
      _profiles[uid] = data;
      return data;
    } finally {
      _inFlight.remove(uid);
    }
  }

  /// Stores a document another path already read, so the next reader does
  /// not pay for the same round trip again. Login reads the profile to
  /// learn the role; every repository after it reuses that read.
  void seed(String uid, Map<String, dynamic> data) {
    _profiles[uid] = data;
  }

  /// Drops one document: after a write that changes it, the next read must
  /// see the new values instead of the session copy.
  void evict(String uid) {
    _profiles.remove(uid);
    _inFlight.remove(uid);
  }

  void clear() {
    _profiles.clear();
    _inFlight.clear();
  }
}

/// The cache the app reads through. Logging out clears it.
final userProfileCache = UserProfileCache();

/// The signed-in student's own record, read once per session and shared by
/// the dashboard profile and the lecture list scope, which used to each
/// fetch it separately on a cold start. Writes that change the record
/// (renewal, device binding) evict it; logging out clears it.
final studentDocCache = UserProfileCache(collection: 'students');
