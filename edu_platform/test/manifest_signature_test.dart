import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/features/update/domain/manifest_signature.dart';

Future<({SimpleKeyPair pair, String publicKey})> _key() async {
  final pair = await Ed25519().newKeyPair();
  final public = await pair.extractPublicKey();
  return (pair: pair, publicKey: base64Encode(public.bytes));
}

Future<String> _sign(SimpleKeyPair pair, Map<String, Object?> manifest) async {
  final signature = await Ed25519().sign(
    utf8.encode(canonicalManifest(manifest)),
    keyPair: pair,
  );
  return base64Encode(signature.bytes);
}

void main() {
  final manifest = <String, Object?>{
    'versionCode': 2040,
    'versionName': '1.0.0',
    'changelog': 'إصلاحات.',
    'apkUrl': 'https://example.test/madarek.apk',
    'sha256': 'a' * 64,
    'sizeBytes': 24000000,
  };

  test('a signed manifest verifies with the pinned key', () async {
    final key = await _key();
    final signed = {...manifest, 'signature': await _sign(key.pair, manifest)};
    expect(await verifyManifestSignature(signed, publicKey: key.publicKey), isNull);
  });

  test('a changed field breaks the signature', () async {
    final key = await _key();
    final signed = {...manifest, 'signature': await _sign(key.pair, manifest)};
    final tampered = {...signed, 'versionCode': 9999};
    expect(await verifyManifestSignature(tampered, publicKey: key.publicKey), isNotNull);
  });

  test('another key does not verify it', () async {
    final signer = await _key();
    final other = await _key();
    final signed = {...manifest, 'signature': await _sign(signer.pair, manifest)};
    expect(await verifyManifestSignature(signed, publicKey: other.publicKey), isNotNull);
  });

  test('an unsigned manifest is refused, not trusted', () async {
    final key = await _key();
    expect(await verifyManifestSignature(manifest, publicKey: key.publicKey), isNotNull);
  });

  test('no pinned key means nothing can be trusted', () async {
    expect(await verifyManifestSignature(manifest, publicKey: ''), isNotNull);
  });

  test('the canonical bytes do not depend on key order', () async {
    final key = await _key();
    final reordered = <String, Object?>{
      'sizeBytes': manifest['sizeBytes'],
      'sha256': manifest['sha256'],
      'apkUrl': manifest['apkUrl'],
      'changelog': manifest['changelog'],
      'versionName': manifest['versionName'],
      'versionCode': manifest['versionCode'],
    };
    final signed = {...manifest, 'signature': await _sign(key.pair, manifest)};
    final shuffled = {...reordered, 'signature': signed['signature']};
    expect(await verifyManifestSignature(shuffled, publicKey: key.publicKey), isNull);
  });

  test('a signature that is not base64 is refused', () async {
    final key = await _key();
    expect(
      await verifyManifestSignature(
        {...manifest, 'signature': 'not base64!!'},
        publicKey: key.publicKey,
      ),
      isNotNull,
    );
  });
}
