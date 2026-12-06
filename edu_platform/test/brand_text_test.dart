import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/shared/utils/score_label.dart';

/// The app name written with a fatha over the first letter, which is how it is
/// usually vocalised. The Cairo font draws that combining mark in a way that
/// turns the م into a ق, so the header reads "قدارك" instead of "مدارك".
const _vocalisedBrand = '\u0645\u064E\u062F\u0627\u0631\u0643';
const _brand = '\u0645\u062F\u0627\u0631\u0643';

void main() {
  test('the app name is written without the mark the font mangles', () {
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final text = entity.readAsStringSync();
      if (text.contains(_vocalisedBrand)) offenders.add(entity.path);
    }
    expect(
      offenders,
      isEmpty,
      reason: 'use $_brand (no fatha) so the header does not read as قدارك',
    );
  });

  test('a grade reads "4 من 6", never with a slash', () {
    expect(scoreLabel(4, 6), '4 من 6');
    expect(scoreLabel(10, 10), '10 من 10');
    expect(scoreLabel(4, 6), isNot(contains('/')));
    expect(scoreLabel(0, 5), '0 من 5');
  });
}
