import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// The Ed25519 public key the app trusts for update manifests.
///
/// It is pinned in the app, not fetched: a key that arrives over the same channel
/// it is meant to protect proves nothing. Replacing it means shipping a build,
/// which is the point - an attacker who can write to the repository still cannot
/// make an installed app believe a manifest they signed.
///
/// The value is filled in when the first signed release is cut; until then the
/// app treats every manifest as unverifiable rather than as trusted.
const trustedManifestPublicKey = String.fromEnvironment(
  'MANIFEST_PUBLIC_KEY',
  defaultValue: '',
);

/// Whether a manifest carries a signature this build can check.
bool get manifestSignatureEnforced => trustedManifestPublicKey.isNotEmpty;

/// The bytes a signature covers: the manifest as JSON with sorted keys and the
/// `signature` field removed, so signing the file twice gives the same bytes and
/// a reordered or reformatted file cannot break verification.
String canonicalManifest(Map<String, Object?> manifest) {
  final sorted = <String, Object?>{
    for (final key in manifest.keys.where((key) => key != 'signature').toList()
      ..sort())
      key: manifest[key],
  };
  return jsonEncode(sorted);
}

/// Why a manifest cannot be trusted, or null when the signature checks out.
///
/// Every answer here is a reason the app must NOT act on the manifest: a
/// signature that cannot be checked is not a signature that passed.
Future<String?> verifyManifestSignature(
  Map<String, Object?> manifest, {
  required String publicKey,
}) async {
  if (publicKey.isEmpty) return 'مفيش مفتاح توقيع مثبت في النسخة دي.';
  final signature = manifest['signature'];
  if (signature is! String || signature.isEmpty) {
    return 'المانيفست مش موقّع.';
  }
  final List<int> signatureBytes;
  final List<int> keyBytes;
  try {
    signatureBytes = base64Decode(signature);
    keyBytes = base64Decode(publicKey);
  } on FormatException {
    return 'التوقيع أو المفتاح مش بصيغة صحيحة.';
  }
  try {
    final ok = await Ed25519().verify(
      utf8.encode(canonicalManifest(manifest)),
      signature: Signature(signatureBytes, publicKey: SimplePublicKey(keyBytes, type: KeyPairType.ed25519)),
    );
    return ok ? null : 'التوقيع مش مطابق للمانيفست.';
  } catch (_) {
    return 'تعذر التحقق من التوقيع.';
  }
}
