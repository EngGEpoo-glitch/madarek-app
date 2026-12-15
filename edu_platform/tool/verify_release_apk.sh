#!/usr/bin/env bash
# Refuses to publish an APK that is not signed with the release certificate.
#
# The failure this exists for: a build that silently falls back to the debug key
# produces an APK that installs on a fresh phone and can never install over the
# copy students already have, because Android refuses an upgrade signed with a
# different key. Publishing it as "latest" would push that dead end to everyone.
#
# It does not trust one tool. Three independent readers try to read the signing
# certificate - apksigner, keytool on the APK as a signed JAR, and keytool on the
# signature block inside META-INF - and the check passes when any of them returns
# the expected SHA-256. Every reader that fails says why: nothing is swallowed,
# because "no certificate found" with no reason is what made the first version of
# this check fail on CI and take a whole build with it.
#
# Usage: verify_release_apk.sh <apk> [expected-sha256]
# The expected digest comes from the argument or from RELEASE_CERT_SHA256.
set -uo pipefail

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
wanted="$(printf '%s' "$expected" | normalise)"

found=""
problems=""

note_problem() { problems="${problems}${1}"$'\n'; }

# 1. apksigner, when the Android SDK is there. It reads v2 and v3 signatures.
apksigner="${APKSIGNER:-}"
if [ -z "$apksigner" ]; then
  sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
  if [ -n "$sdk" ] && [ -d "$sdk/build-tools" ]; then
    apksigner="$(find "$sdk/build-tools" -name apksigner -type f 2>/dev/null | sort -V | tail -1)"
  fi
fi
if [ -z "$apksigner" ] || [ ! -x "$apksigner" ]; then
  note_problem "apksigner: not found, so this reader is skipped"
else
  output="$("$apksigner" verify --print-certs "$apk" 2>&1)"
  status=$?
  if [ "$status" -ne 0 ]; then
    note_problem "apksigner exited $status: $(printf '%s' "$output" | tr '\n' ' ' | cut -c1-400)"
  else
    # The prefix moved: build-tools up to 36 print "Signer #1 certificate
    # SHA-256 digest:", and build-tools 37 prints "V2 Signer: certificate
    # SHA-256 digest:" (and "V3 Signer:" for a v3 signature). The prefix is not
    # the contract - the digest is - so every line that carries one is read, and
    # each digest found is compared.
    digests="$(printf '%s\n' "$output" | sed -n 's/.*certificate SHA-256 digest: *//p')"
    if [ -n "$digests" ]; then
      while read -r line; do
        line="$(printf '%s' "$line" | normalise)"
        [ -n "$line" ] && found="${found}${line} apksigner"$'\n'
      done <<< "$digests"
    else
      note_problem "apksigner ran but printed no certificate SHA-256 digest line: $(printf '%s' "$output" | tr '\n' ' ' | cut -c1-400)"
    fi
  fi
fi

# 2. keytool on the APK as a signed JAR: reads the v1 (JAR) signature.
if command -v keytool >/dev/null 2>&1; then
  output="$(keytool -printcert -jarfile "$apk" 2>&1)"
  status=$?
  if [ "$status" -ne 0 ]; then
    note_problem "keytool -jarfile exited $status: $(printf '%s' "$output" | tr '\n' ' ' | cut -c1-400)"
  else
    digest="$(printf '%s\n' "$output" | sed -n 's/^[[:space:]]*SHA256: //p' | head -1 | normalise)"
    if [ -n "$digest" ]; then
      found="${found}${digest} keytool-jarfile"$'\n'
    else
      note_problem "keytool -jarfile ran but printed no SHA256 line: $(printf '%s' "$output" | tr '\n' ' ' | cut -c1-400)"
    fi
  fi
else
  note_problem "keytool: not found, so the jar readers are skipped"
fi

# 3. The signature block inside the archive, read directly. This is the reader
# that survives an APK signed only the old way, and a keytool that refuses the
# whole jar.
if command -v unzip >/dev/null 2>&1 && command -v keytool >/dev/null 2>&1; then
  block="$(unzip -Z1 "$apk" 2>/dev/null | grep -iE '^META-INF/.*\.(RSA|DSA|EC)$' | head -1)"
  if [ -z "$block" ]; then
    note_problem "META-INF: no v1 signature block in the archive (an APK signed only with v2/v3 has none)"
  else
    tmp="$(mktemp -d)"
    if unzip -p "$apk" "$block" > "$tmp/block" 2>/dev/null; then
      output="$(keytool -printcert -file "$tmp/block" 2>&1)"
      status=$?
      if [ "$status" -ne 0 ]; then
        note_problem "keytool on $block exited $status: $(printf '%s' "$output" | tr '\n' ' ' | cut -c1-400)"
      else
        digest="$(printf '%s\n' "$output" | sed -n 's/^[[:space:]]*SHA256: //p' | head -1 | normalise)"
        if [ -n "$digest" ]; then
          found="${found}${digest} signature-block"$'\n'
        else
          note_problem "keytool on $block printed no SHA256 line"
        fi
      fi
    else
      note_problem "META-INF: could not extract $block"
    fi
    rm -rf "$tmp"
  fi
else
  note_problem "unzip or keytool: not found, so the signature block reader is skipped"
fi

while read -r digest reader; do
  [ -n "${digest:-}" ] || continue
  if [ "$digest" = "$wanted" ]; then
    echo "signed with the release certificate ($digest, read by $reader)"
    exit 0
  fi
done <<< "$found"

{
  echo "::error::the APK is not signed with the release certificate."
  echo "expected: $wanted"
  if [ -n "$found" ]; then
    echo "found:"
    printf '%s' "$found" | while read -r digest reader; do
      [ -n "${digest:-}" ] && echo "  $digest ($reader)"
    done
  else
    echo "found: nothing - no reader could read a certificate"
  fi
  echo "what each reader said:"
  printf '%s' "$problems" | sed 's/^/  /'
  echo "Publishing this APK would give students an update that cannot install over the app they already have."
} >&2
exit 1
