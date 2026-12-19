import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/data/user_profile_cache.dart';

void main() {
  late int calls;
  late UserProfileCache cache;

  setUp(() {
    calls = 0;
    cache = UserProfileCache(
      read: (uid) async {
        calls++;
        return {'role': 'student', 'studentId': 'sid-$uid'};
      },
    );
  });

  // The reader is injected, so no database instance is needed here.
  const firestore = null;

  test('the profile is read once and reused', () async {
    final first = await cache.profileFor(firestore, 'uid-1');
    final second = await cache.profileFor(firestore, 'uid-1');

    expect(calls, 1);
    expect(first['role'], 'student');
    expect(second['studentId'], 'sid-uid-1');
    expect(cache.reads, 1);
  });

  test('two screens opening at once share one read', () async {
    await Future.wait([
      cache.profileFor(firestore, 'uid-1'),
      cache.profileFor(firestore, 'uid-1'),
    ]);

    expect(calls, 1);
  });

  test('a different account is read separately', () async {
    await cache.profileFor(firestore, 'uid-1');
    await cache.profileFor(firestore, 'uid-2');

    expect(calls, 2);
  });

  test('logging out clears it, so the next session reads again', () async {
    await cache.profileFor(firestore, 'uid-1');
    cache.clear();
    await cache.profileFor(firestore, 'uid-1');

    expect(calls, 2);
  });

  test('a seeded document is reused without a read', () async {
    cache.seed('uid-1', {'role': 'teacher'});
    final profile = await cache.profileFor(firestore, 'uid-1');

    expect(calls, 0);
    expect(profile['role'], 'teacher');
  });

  test('evicting one document forces only that one to re-read', () async {
    await cache.profileFor(firestore, 'uid-1');
    await cache.profileFor(firestore, 'uid-2');
    cache.evict('uid-1');
    await cache.profileFor(firestore, 'uid-1');
    await cache.profileFor(firestore, 'uid-2');

    expect(calls, 3);
  });

  test('a failed read is not cached', () async {
    var attempts = 0;
    final failing = UserProfileCache(
      read: (uid) async {
        attempts++;
        if (attempts == 1) throw StateError('offline');
        return {'role': 'teacher'};
      },
    );

    await expectLater(
      failing.profileFor(firestore, 'uid-1'),
      throwsA(isA<StateError>()),
    );
    final profile = await failing.profileFor(firestore, 'uid-1');

    expect(attempts, 2);
    expect(profile['role'], 'teacher');
  });
}
