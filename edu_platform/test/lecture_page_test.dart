import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/features/lecture/domain/lecture_page.dart';
import 'package:madarek/shared/models/lecture.dart';

Lecture _lecture(int sequence) => Lecture(
  id: 'lecture-$sequence',
  title: 'محاضرة $sequence',
  teacherId: 'teacher-1',
  grade: 3,
  sequence: sequence,
  videoUrl: '',
);

void main() {
  test('a short page is the last page', () {
    final page = LecturePage.from([_lecture(1), _lecture(2)], 5);
    expect(page.items.map((l) => l.sequence), [1, 2]);
    expect(page.hasMore, isFalse);
    expect(page.nextCursor, isNull);
  });

  test('a page of exactly the limit has no more, and shows everything', () {
    final page = LecturePage.from(
      [for (var i = 1; i <= 5; i++) _lecture(i)],
      5,
    );
    expect(page.items, hasLength(5));
    expect(page.hasMore, isFalse);
    expect(page.nextCursor, isNull);
  });

  test('the extra document proves a next page and is not shown', () {
    final page = LecturePage.from(
      [for (var i = 1; i <= 6; i++) _lecture(i)],
      5,
    );
    expect(page.items, hasLength(5));
    expect(page.hasMore, isTrue);
    expect(page.nextCursor?.sequence, 5);
  });

  test('an empty answer is an empty last page', () {
    final page = LecturePage.from([], 20);
    expect(page.items, isEmpty);
    expect(page.hasMore, isFalse);
  });
}
