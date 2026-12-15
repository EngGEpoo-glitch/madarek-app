// Signs the update manifest with the Ed25519 key the app pins.
//
// The signature covers the manifest as JSON with sorted keys and the signature
// field removed, so reformatting or reordering the file cannot break it. The app
// refuses any manifest it cannot verify, which is why this runs before anything
// is published.
//
//   MANIFEST_SIGNING_KEY=<base64 seed> dart run tool/sign_manifest.dart version.json
//
// With no seed in the environment it fails: an unsigned manifest would be
// refused by every build that pins a key, so publishing one is a silent way to
// stop all updates.
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

import 'package:madarek/features/update/domain/manifest_signature.dart';

Future<void> main(List<String> args) async {
  final path = args.isEmpty ? 'version.json' : args.first;
  final seed = Platform.environment['MANIFEST_SIGNING_KEY'] ?? '';
  if (seed.isEmpty) {
    stderr.writeln('MANIFEST_SIGNING_KEY is not set; refusing to publish an unsigned manifest.');
    exit(1);
  }
  final file = File(path);
  if (!file.existsSync()) {
    stderr.writeln('no manifest at $path');
    exit(1);
  }
  final decoded = jsonDecode(file.readAsStringSync());
  if (decoded is! Map) {
    stderr.writeln('$path is not a JSON object');
    exit(1);
  }
  final manifest = decoded.cast<String, Object?>()..remove('signature');
  final keyPair = await Ed25519().newKeyPairFromSeed(base64Decode(seed));
  final signature = await Ed25519().sign(
    utf8.encode(canonicalManifest(manifest)),
    keyPair: keyPair,
  );
  manifest['signature'] = base64Encode(signature.bytes);
  file.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(manifest)}\n');
  final public = await keyPair.extractPublicKey();
  stdout.writeln('signed $path with ${base64Encode(public.bytes)}');
}
