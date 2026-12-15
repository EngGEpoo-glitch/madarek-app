import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/data/paged_result.dart';

void main() {
  test('a short page is the last page', () {
    final page = pageOf<int>([1, 2], 5);
    expect(page.items, [1, 2]);
    expect(page.hasMore, isFalse);
    expect(page.nextCursor, isNull);
  });

  test('a page of exactly the limit shows everything and has no more', () {
    final page = pageOf<int>([1, 2, 3, 4, 5], 5);
    expect(page.items, [1, 2, 3, 4, 5]);
    expect(page.hasMore, isFalse);
  });

  test('the extra document proves a next page and is not shown', () {
    final page = pageOf<int>([1, 2, 3, 4, 5, 6], 5);
    expect(page.items, [1, 2, 3, 4, 5]);
    expect(page.hasMore, isTrue);
    expect(page.nextCursor, 5);
  });

  test('an empty answer is an empty last page', () {
    final page = pageOf<int>(<int>[], 20);
    expect(page.items, isEmpty);
    expect(page.hasMore, isFalse);
  });
}
