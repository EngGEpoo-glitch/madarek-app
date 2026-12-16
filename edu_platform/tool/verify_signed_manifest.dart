// Checks a manifest's signature against the public key the app pins.
//
//   dart run tool/verify_signed_manifest.dart version.json <base64 public key>
//
// Exits non-zero when the signature is missing, wrong, or from another key, so a
// release step can refuse to publish a manifest the app would reject.
import 'dart:convert';
import 'dart:io';

import 'package:madarek/features/update/domain/manifest_signature.dart';

Future<void> main(List<String> args) async {
  if (args.length < 2) {
    stderr.writeln('usage: verify_signed_manifest.dart <manifest> <public key>');
    exit(2);
  }
  final decoded = jsonDecode(File(args[0]).readAsStringSync());
  if (decoded is! Map) {
    stderr.writeln('${args[0]} is not a JSON object');
    exit(1);
  }
  final refusal = await verifyManifestSignature(
    decoded.cast<String, Object?>(),
    publicKey: args[1],
  );
  if (refusal != null) {
    stderr.writeln('REFUSED: $refusal');
    exit(1);
  }
  stdout.writeln('verified');
}
