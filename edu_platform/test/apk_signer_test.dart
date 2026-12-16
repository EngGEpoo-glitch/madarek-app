import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/features/update/domain/apk_signer.dart';

/// Builds the bytes an APK's signing block lives in: the id/value pairs, the
/// size fields on both sides, and the magic that marks the block.
Uint8List _signingBlock(List<(int, Uint8List)> pairs) {
  final body = BytesBuilder();
  for (final (id, value) in pairs) {
    final pair = BytesBuilder();
    pair.add(_uint64(value.length + 4));
    pair.add(_uint32(id));
    pair.add(value);
    body.add(pair.takeBytes());
  }
  final size = body.length + 24;
  final block = BytesBuilder();
  block.add(_uint64(size));
  block.add(body.takeBytes());
  block.add(_uint64(size));
  block.add(List<int>.from('APK Sig Block 42'.codeUnits));
  return block.takeBytes();
}

/// A v2 or v3 block whose first signer carries one certificate.
Uint8List _signedValue(List<int> certificate, {bool v3 = false}) {
  final certificates = BytesBuilder()..add(_lengthPrefixed(certificate));
  final signedData = BytesBuilder()
    ..add(_lengthPrefixed(_uint32(0x0103) + _lengthPrefixed(List<int>.filled(32, 7))))
    ..add(_lengthPrefixed(certificates.takeBytes()))
    ..add(_lengthPrefixed(const []));
  final signer = BytesBuilder()
    ..add(_lengthPrefixed(signedData.takeBytes()));
  if (v3) signer.add(_uint32(24) + _uint32(35));
  signer
    ..add(_lengthPrefixed(_lengthPrefixed(const [1, 2, 3])))
    ..add(_lengthPrefixed(List<int>.filled(32, 9)));
  return Uint8List.fromList(_lengthPrefixed(_lengthPrefixed(signer.takeBytes())));
}

List<int> _uint32(int value) {
  final data = ByteData(4)..setUint32(0, value, Endian.little);
  return data.buffer.asUint8List();
}

List<int> _uint64(int value) {
  final data = ByteData(8)..setUint64(0, value, Endian.little);
  return data.buffer.asUint8List();
}

List<int> _lengthPrefixed(List<int> body) => [..._uint32(body.length), ...body];

/// An APK-shaped file: some content, the signing block, a central directory and
/// the end record that says where that directory starts.
Uint8List _apk({List<int>? certificate, bool v3 = false}) {
  final file = BytesBuilder()..add(List<int>.filled(100, 0x41));
  if (certificate != null) {
    file.add(
      _signingBlock([(v3 ? 0xf05368c0 : 0x7109871a, _signedValue(certificate, v3: v3))]),
    );
  }
  final centralDirectory = List<int>.filled(64, 0x42);
  final offset = file.length;
  file.add(centralDirectory);
  // The end record is 22 bytes: magic, disk numbers, entry counts, the central
  // directory's size and offset, then the comment length.
  final eocd = BytesBuilder()
    ..add(List<int>.from([0x50, 0x4b, 0x05, 0x06]))
    ..add(_uint32(0)) // this disk and the one the directory starts on
    ..add(_uint32(1)) // entries on this disk and in total
    ..add(_uint32(centralDirectory.length))
    ..add(_uint32(offset))
    ..add([0, 0]); // no comment
  file.add(eocd.takeBytes());
  return file.takeBytes();
}

/// A certificate-shaped blob: a DER SEQUENCE, which is all the reader needs.
final _certificate = <int>[0x30, 0x0a, ...List<int>.filled(10, 0x5a)];

void main() {
  late Directory work;

  setUp(() async {
    work = await Directory.systemTemp.createTemp('apk-signer-test');
  });

  tearDown(() async {
    if (work.existsSync()) await work.delete(recursive: true);
  });

  Future<File> write(String name, List<int> bytes) async {
    final file = File('${work.path}/$name');
    await file.writeAsBytes(bytes);
    return file;
  }

  group('reading the certificate an APK was signed with', () {
    test('a v2 block gives the certificate digest', () async {
      final file = await write('v2.apk', _apk(certificate: _certificate));
      expect(await apkSignerSha256(file), sha256.convert(_certificate).toString());
    });

    test('a v3 block gives the same digest', () async {
      final file = await write('v3.apk', _apk(certificate: _certificate, v3: true));
      expect(await apkSignerSha256(file), sha256.convert(_certificate).toString());
    });

    test('a file with no signing block has no signer, and says so by returning null', () async {
      final file = await write('unsigned.apk', _apk());
      expect(await apkSignerSha256(file), isNull);
    });

    test('a file cut short is not read as signed', () async {
      final whole = _apk(certificate: _certificate);
      final file = await write('short.apk', whole.sublist(0, whole.length ~/ 2));
      expect(await apkSignerSha256(file), isNull);
    });

    test('a file that does not exist is null, not an exception', () async {
      expect(await apkSignerSha256(File('${work.path}/nothing.apk')), isNull);
    });
  });

  group('the refusal before the installer opens', () {
    const mine = 'AA:BB:CC';

    test('the same key, written differently, is not a refusal', () {
      expect(
        signerRefusal(buildCertSha256: mine, apkCertSha256: 'aabbcc'),
        isNull,
      );
    });

    test('a different key asks for a fresh install in plain words', () {
      final refusal = signerRefusal(
        buildCertSha256: mine,
        apkCertSha256: 'ddeeff',
      );
      expect(refusal, isNotNull);
      expect(refusal, contains('تحذف التطبيق وتركبه من جديد'));
    });

    test('an update with no readable signature is refused when this build knows its own', () {
      expect(
        signerRefusal(buildCertSha256: mine, apkCertSha256: null),
        isNotNull,
      );
    });

    test('a build that does not know its own signer refuses nothing it cannot judge', () {
      expect(
        signerRefusal(buildCertSha256: '', apkCertSha256: 'ddeeff'),
        isNull,
      );
      expect(
        signerRefusal(buildCertSha256: null, apkCertSha256: 'ddeeff'),
        isNull,
      );
    });
  });
}
