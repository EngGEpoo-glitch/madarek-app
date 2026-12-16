import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/features/update/data/update_source.dart';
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
    'versionCode': 2010,
    'versionName': '1.0.0',
    'changelog': 'إصلاحات.',
    'apkUrl': 'https://example.test/madarek.apk',
    'sha256': 'a' * 64,
    'sizeBytes': 24000000,
  };

  late HttpServer server;
  late String address;
  late Map<String, Object?> body;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    address = 'http://127.0.0.1:${server.port}/version.json';
    server.listen((request) async {
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(body));
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  test('a signed manifest is read when the key matches', () async {
    final key = await _key();
    body = {...manifest, 'signature': await _sign(key.pair, manifest)};
    final source = HttpUpdateSource(publicKey: key.publicKey, addresses: [address]);
    final latest = await source.latestBuild();
    expect(latest, isNotNull);
    expect(latest!.build, 2010);
  });

  test('a build with no pinned key refuses a manifest even when it is signed', () async {
    // This is the fail-closed case: no key must mean "trust nothing", never
    // "trust anything". The build is stopped before it is published, and this
    // is the lock that holds if one ever slips through.
    final key = await _key();
    body = {...manifest, 'signature': await _sign(key.pair, manifest)};
    final source = HttpUpdateSource(publicKey: '', addresses: [address]);
    expect(await source.latestBuild(), isNull);
  });

  test('a manifest signed by another key is dropped', () async {
    final signer = await _key();
    final other = await _key();
    body = {...manifest, 'signature': await _sign(signer.pair, manifest)};
    final source = HttpUpdateSource(publicKey: other.publicKey, addresses: [address]);
    expect(await source.latestBuild(), isNull);
  });

  test('a manifest whose fields changed after signing is dropped', () async {
    final key = await _key();
    final signature = await _sign(key.pair, manifest);
    body = {...manifest, 'versionCode': 9999, 'signature': signature};
    final source = HttpUpdateSource(publicKey: key.publicKey, addresses: [address]);
    expect(await source.latestBuild(), isNull);
  });
}
