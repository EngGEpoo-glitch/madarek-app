import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/services/batched_loader.dart';

void main() {
  test('reads a shared document once', () async {
    final reads = <String>[];
    final loaded = await loadEach<String>(['a', 'b', 'a', 'c', 'b'], (id) async {
      reads.add(id);
      return id.toUpperCase();
    });

    expect(loaded, {'a': 'A', 'b': 'B', 'c': 'C'});
    expect(reads, ['a', 'b', 'c']);
  });

  test('loads nothing when there is nothing to load', () async {
    var calls = 0;
    final loaded = await loadEach<String>(const [], (id) async {
      calls++;
      return id;
    });

    expect(loaded, isEmpty);
    expect(calls, 0);
  });

  test('keeps reads inside a batch while loading a large set', () async {
    var inFlight = 0;
    var peak = 0;
    final loaded = await loadEach<String>(
      List.generate(45, (index) => 'id$index'),
      (id) async {
        inFlight++;
        if (inFlight > peak) peak = inFlight;
        await Future<void>.delayed(Duration.zero);
        inFlight--;
        return id;
      },
      batchSize: 10,
    );

    expect(loaded.length, 45);
    expect(loaded['id44'], 'id44');
    expect(peak, lessThanOrEqualTo(10));
    // Batches overlap rather than running one read after another.
    expect(peak, greaterThan(1));
  });

  test('stops the whole load when a read fails', () async {
    var reads = 0;
    await expectLater(
      loadEach<String>(['a', 'b', 'c', 'd'], (id) async {
        reads++;
        if (id == 'b') throw StateError('read failed');
        return id;
      }, batchSize: 2),
      throwsA(isA<StateError>()),
    );
    expect(reads, 2);
  });

  test('rejects a batch size that cannot make progress', () {
    expect(
      () => loadEach<String>(['a'], (id) async => id, batchSize: 0),
      throwsArgumentError,
    );
  });
}
