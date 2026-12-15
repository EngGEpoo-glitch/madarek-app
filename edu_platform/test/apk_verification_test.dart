import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/features/update/domain/apk_verification.dart';

void main() {
  const sha =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

  test('a file that matches the manifest is installable', () {
    expect(
      verifyDownload(
        actualSize: 24117248,
        actualSha256: sha,
        expectedSize: 24117248,
        expectedSha256: sha,
      ),
      isNull,
    );
  });

  test('a file that is shorter than the manifest is refused, with the sizes', () {
    final reason = verifyDownload(
      actualSize: 1000,
      actualSha256: sha,
      expectedSize: 24117248,
      expectedSha256: sha,
    );
    expect(reason, isNotNull);
    expect(reason, contains('1000'));
    expect(reason, contains('24117248'));
  });

  test('a file whose sha256 is different is refused as damaged', () {
    final reason = verifyDownload(
      actualSize: 24117248,
      actualSha256: 'f' * 64,
      expectedSize: 24117248,
      expectedSha256: sha,
    );
    expect(reason, isNotNull);
    expect(reason, contains('تالف'));
  });

  test('the sha comparison does not care about case', () {
    expect(
      verifyDownload(
        actualSize: 10,
        actualSha256: sha,
        expectedSha256: sha.toUpperCase(),
      ),
      isNull,
    );
  });

  test('an empty download is refused even with no manifest size', () {
    expect(
      verifyDownload(actualSize: 0, actualSha256: sha),
      isNotNull,
    );
  });

  test('with no size and no sha in the manifest, a real file still passes', () {
    expect(
      verifyDownload(actualSize: 24117248, actualSha256: sha),
      isNull,
    );
  });

  test('the size check runs even when the sha is not published', () {
    expect(
      verifyDownload(
        actualSize: 999,
        actualSha256: sha,
        expectedSize: 24117248,
      ),
      isNotNull,
    );
  });
}
