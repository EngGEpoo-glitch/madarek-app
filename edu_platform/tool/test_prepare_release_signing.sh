#!/usr/bin/env bash
# Proves the two halves of the signing gate: a missing secret stops the build,
# and a complete set writes the keystore and key.properties.
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
prepare="$here/prepare_release_signing.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

failures=0
expect() { # name, want, then env assignments via a wrapper
  local name="$1" want="$2"; shift 2
  "$@" >"$work/out" 2>&1
  local got=$?
  if [ "$got" -eq "$want" ]; then
    printf 'OK          %s\n' "$name"
  else
    printf 'WRONG       %s (exit %s, wanted %s)\n' "$name" "$got" "$want"
    sed -n '1,3p' "$work/out"
    failures=$((failures + 1))
  fi
}

keystore_b64="$(printf 'pretend-keystore-bytes' | base64)"

expect 'no keystore secret stops the build' 1 \
  env -u KEYSTORE_BASE64 -u STORE_PASSWORD -u KEY_ALIAS -u KEY_PASSWORD \
  bash "$prepare" "$work/a"

expect 'a keystore with no password stops the build' 1 \
  env -u STORE_PASSWORD -u KEY_ALIAS -u KEY_PASSWORD KEYSTORE_BASE64="$keystore_b64" \
  bash "$prepare" "$work/b"

expect 'an empty base64 blob stops the build' 1 \
  env KEYSTORE_BASE64="" STORE_PASSWORD=p KEY_ALIAS=a KEY_PASSWORD=p \
  bash "$prepare" "$work/c"

expect 'a complete set writes the keystore and key.properties' 0 \
  env KEYSTORE_BASE64="$keystore_b64" STORE_PASSWORD=storepass KEY_ALIAS=upload KEY_PASSWORD=keypass \
  bash "$prepare" "$work/d"

if [ ! -s "$work/d/app/upload-keystore.jks" ]; then
  printf 'WRONG       the keystore file was not written\n'
  failures=$((failures + 1))
else
  printf 'OK          the keystore file is written\n'
fi
if grep -q 'keyAlias=upload' "$work/d/key.properties" 2>/dev/null; then
  printf 'OK          key.properties names the alias\n'
else
  printf 'WRONG       key.properties is missing the alias\n'
  failures=$((failures + 1))
fi

if [ "$failures" -ne 0 ]; then
  printf '\nRESULT: FAILED. %s case(s) wrong.\n' "$failures"
  exit 1
fi
printf '\nRESULT: PASSED. No keystore secret, no release build.\n'
