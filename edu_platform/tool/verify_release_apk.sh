#!/usr/bin/env bash
# Refuses to publish an APK that is not signed with the release certificate.
#
# The failure this exists for: a build that silently falls back to the debug key
# produces an APK that installs on a phone but can never install over the copy
# students already have, because Android refuses an upgrade signed with a
# different key. Publishing it as "latest" would push that dead end to everyone.
#
# Usage: verify_release_apk.sh <apk> [expected-sha256]
# The expected digest comes from the argument or from RELEASE_CERT_SHA256.
# Exit 0 only when the APK's signer certificate matches it exactly.
set -euo pipefail

apk="${1:-}"
expected="${2:-${RELEASE_CERT_SHA256:-}}"

if [ -z "$apk" ]; then
  echo "::error::no APK path given" >&2
  exit 1
fi
if [ ! -f "$apk" ]; then
  echo "::error::the APK is missing: $apk" >&2
  exit 1
fi
if [ -z "$expected" ]; then
  echo "::error::RELEASE_CERT_SHA256 is not set, so there is nothing to check the APK against. Set the repository variable to the SHA-256 of the release certificate." >&2
  exit 1
fi

normalise() { tr -d ':' | tr 'A-F' 'a-f' | tr -d '[:space:]'; }

apksigner="${APKSIGNER:-}"
if [ -z "$apksigner" ]; then
  sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
  if [ -n "$sdk" ] && [ -d "$sdk/build-tools" ]; then
    apksigner="$(find "$sdk/build-tools" -name apksigner -type f | sort -V | tail -1)"
  fi
fi
if [ -z "$apksigner" ] || [ ! -x "$apksigner" ]; then
  echo "::error::apksigner was not found, so the signing certificate cannot be read" >&2
  exit 1
fi

digest="$("$apksigner" verify --print-certs "$apk" 2>/dev/null \
  | sed -n 's/^Signer #1 certificate SHA-256 digest: //p' \
  | head -1 | normalise)"

if [ -z "$digest" ]; then
  echo "::error::the APK has no signer certificate that apksigner could read" >&2
  exit 1
fi

if [ "$digest" != "$(printf '%s' "$expected" | normalise)" ]; then
  echo "::error::the APK is signed with the wrong certificate ($digest), not the release certificate. Publishing it would give students an update that cannot install over the app they have." >&2
  exit 1
fi

echo "signed with the release certificate: $digest"
