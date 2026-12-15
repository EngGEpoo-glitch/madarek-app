// Generates the Ed25519 key pair that signs update manifests.
//
// Run it once: the public key is pinned in the app (--dart-define
// MANIFEST_PUBLIC_KEY), and the private seed goes into the repository secret
// MANIFEST_SIGNING_KEY. Losing the seed only means generating a new pair and
// shipping a build with the new public key; it does not touch the APK signing
// key, so installed apps still upgrade normally.
//
//   dart run tool/gen_manifest_key.dart
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

Future<void> main() async {
  final algorithm = Ed25519();
  final keyPair = await algorithm.newKeyPair();
  final public = await keyPair.extractPublicKey();
  final private = await keyPair.extractPrivateKeyBytes();
  stdout.writeln('public (MANIFEST_PUBLIC_KEY): ${base64Encode(public.bytes)}');
  stdout.writeln('private seed (MANIFEST_SIGNING_KEY): ${base64Encode(private)}');
}
