import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/features/honor_roll/domain/award_batches.dart';

void main() {
  test('every item is visited once, in order', () async {
    final seen = <int>[];
    final results = await inBatches<int, int>([1, 2, 3, 4, 5], 2, (item) async {
      seen.add(item);
      return item * 10;
    });
    expect(seen, [1, 2, 3, 4, 5]);
    expect(results, [10, 20, 30, 40, 50]);
  });

  test('no more than one batch is in flight at a time', () async {
    var inFlight = 0;
    var peak = 0;
    await inBatches<int, int>([for (var i = 0; i < 10; i++) i], 3, (item) async {
      inFlight++;
      peak = inFlight > peak ? inFlight : peak;
      await Future<void>.delayed(const Duration(milliseconds: 1));
      inFlight--;
      return item;
    });
    expect(peak, lessThanOrEqualTo(3));
  });

  test('an empty list runs nothing', () async {
    var calls = 0;
    final results = await inBatches<int, int>([], 5, (item) async {
      calls++;
      return item;
    });
    expect(calls, 0);
    expect(results, isEmpty);
  });

  test('a batch size below one is a programming error, not a silent hang', () {
    expect(
      () => inBatches<int, int>([1], 0, (item) async => item),
      throwsArgumentError,
    );
  });
}
