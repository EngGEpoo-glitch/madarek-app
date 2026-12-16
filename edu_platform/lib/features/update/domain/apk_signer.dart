import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// The certificate this build was signed with, handed in at build time.
///
/// The build records its own signer so the update flow can answer the one
/// question Android answers only after the install fails: is the file it just
/// downloaded signed by the same key as the app that is running? The CI gate
/// compares the built APK's certificate with RELEASE_CERT_SHA256 before
/// publishing, so that variable is the honest answer here.
const buildCertSha256 = String.fromEnvironment('BUILD_CERT_SHA256');

/// Reads the SHA-256 of the certificate that signed an APK, from the APK's own
/// v2 or v3 signature block.
///
/// Returns null when the file cannot be read or carries no signature block this
/// can read - a null is "I do not know", never "it is fine".
Future<String?> apkSignerSha256(File file) async {
  RandomAccessFile? handle;
  try {
    handle = await file.open();
    final length = await handle.length();
    if (length < 32) return null;

    final tailLength = length < 65557 ? length : 65557;
    final tailStart = length - tailLength;
    final tail = await _read(handle, tailStart, tailLength);
    if (tail == null) return null;

    final eocd = _lastIndexOf(tail, _eocdMagic);
    if (eocd < 0 || eocd + 22 > tail.length) return null;

    var centralDirectory = _uint32(tail, eocd + 16);
    if (centralDirectory == 0xFFFFFFFF) {
      // Zip64: the locator sits immediately before the end record and points at
      // the real end record, which carries the offset we need.
      final locator = _lastIndexOf(tail, _zip64LocatorMagic);
      if (locator < 0) return null;
      final zip64End = _uint64(tail, locator + 8);
      final zip64 = await _read(handle, zip64End, 56);
      if (zip64 == null || zip64.length < 56) return null;
      centralDirectory = _uint64(zip64, 48);
    }
    if (centralDirectory <= 0 || centralDirectory > length) return null;

    final footer = await _read(handle, centralDirectory - 24, 24);
    if (footer == null || footer.length < 24) return null;
    if (String.fromCharCodes(footer.sublist(8)) != 'APK Sig Block 42') {
      return null;
    }
    final blockSize = _uint64(footer, 0);
    if (blockSize < 24 || blockSize > length) return null;
    final blockStart = centralDirectory - blockSize - 8;
    if (blockStart < 0) return null;

    final block = await _read(handle, blockStart, blockSize + 8);
    if (block == null || block.length < blockSize + 8) return null;
    if (_uint64(block, 0) != blockSize) return null;

    final pairs = _pairs(block);
    for (final id in const [0x7109871a, 0xf05368c0]) {
      final value = pairs[id];
      if (value == null) continue;
      final cert = _firstCertificate(value, v3: id == 0xf05368c0);
      if (cert == null) continue;
      return sha256.convert(cert).toString();
    }
    return null;
  } catch (_) {
    return null;
  } finally {
    await handle?.close();
  }
}

/// Why this downloaded update must not be handed to the installer, or null when
/// the installer can be trusted to try.
///
/// A build that does not know its own signer says nothing here: it cannot tell,
/// and the installer's own answer is all the student would get anyway.
String? signerRefusal({
  required String? buildCertSha256,
  required String? apkCertSha256,
}) {
  final mine = _normalise(buildCertSha256);
  if (mine == null) return null;
  final theirs = _normalise(apkCertSha256);
  if (theirs == null) {
    return 'ملف التحديث مش موقّع بالتوقيع اللي التطبيق بيتأكد منه، '
        'فمش هينفع يتثبت. جرّب تحمّله تاني من اللينك اللي جالك.';
  }
  if (theirs == mine) return null;
  return 'التحديث ده موقّع بمفتاح مختلف عن النسخة اللي عندك، فأندرويد هيرفض '
      'تركّبه فوقها. لازم تحذف التطبيق وتركبه من جديد.';
}

String? _normalise(String? value) {
  if (value == null) return null;
  final cleaned = value.replaceAll(':', '').replaceAll(RegExp(r'\s'), '').toLowerCase();
  if (cleaned.isEmpty) return null;
  return cleaned;
}

const _eocdMagic = [0x50, 0x4b, 0x05, 0x06];
const _zip64LocatorMagic = [0x50, 0x4b, 0x06, 0x07];

Future<Uint8List?> _read(RandomAccessFile handle, int start, int length) async {
  if (start < 0 || length < 0) return null;
  await handle.setPosition(start);
  final bytes = await handle.read(length);
  if (bytes.length != length) return null;
  return bytes;
}

int _lastIndexOf(List<int> haystack, List<int> needle) {
  for (var i = haystack.length - needle.length; i >= 0; i--) {
    var match = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) return i;
  }
  return -1;
}

int _uint32(List<int> bytes, int at) {
  if (at + 4 > bytes.length) return -1;
  return ByteData.sublistView(Uint8List.fromList(bytes), at, at + 4)
      .getUint32(0, Endian.little);
}

int _uint64(List<int> bytes, int at) {
  if (at + 8 > bytes.length) return -1;
  return ByteData.sublistView(Uint8List.fromList(bytes), at, at + 8)
      .getUint64(0, Endian.little);
}

/// The length-prefixed id/value pairs of the signing block.
Map<int, Uint8List> _pairs(Uint8List block) {
  final pairs = <int, Uint8List>{};
  var at = 8;
  final end = block.length - 24;
  while (at + 12 <= end) {
    final size = _uint64(block, at);
    if (size < 4 || at + 8 + size > end) break;
    final id = _uint32(block, at + 8);
    pairs[id] = Uint8List.sublistView(block, at + 12, at + 8 + size);
    at += 8 + size;
  }
  return pairs;
}

/// The first certificate inside the first signer of a v2 or v3 block.
Uint8List? _firstCertificate(Uint8List value, {required bool v3}) {
  try {
    final (signers, _) = _lengthPrefixedIn(value, 0);
    if (signers.isEmpty) return null;
    final (signer, _) = _lengthPrefixedIn(signers, 0);
    final (signedData, afterSignedData) = _lengthPrefixedIn(signer, 0);
    var at = afterSignedData;
    if (v3) {
      // v3 puts the supported SDK range between the signed data and signatures.
      if (at + 8 > signer.length) return null;
      at += 8;
    }
    final (_, afterDigests) = _lengthPrefixedIn(signedData, 0);
    final (certificates, _) = _lengthPrefixedIn(signedData, afterDigests);
    if (certificates.isEmpty) return null;
    final (certificate, _) = _lengthPrefixedIn(certificates, 0);
    if (certificate.isEmpty) return null;
    return _trimDer(certificate);
  } catch (_) {
    return null;
  }
}

(Uint8List, int) _lengthPrefixedIn(Uint8List bytes, int at) {
  final length = _uint32(bytes, at);
  if (length < 0 || at + 4 + length > bytes.length) {
    throw const FormatException('bad length');
  }
  return (Uint8List.sublistView(bytes, at + 4, at + 4 + length), at + 4 + length);
}

/// The DER body the certificate's own length header describes.
Uint8List? _trimDer(Uint8List certificate) {
  if (certificate.length < 2 || certificate[0] != 0x30) return null;
  var length = certificate[1];
  var header = 2;
  if (length & 0x80 != 0) {
    final count = length & 0x7f;
    if (count == 0 || header + count > certificate.length) return null;
    length = 0;
    for (var i = 0; i < count; i++) {
      length = (length << 8) | certificate[header + i];
    }
    header += count;
  }
  if (header + length > certificate.length) return null;
  return Uint8List.sublistView(certificate, 0, header + length);
}
