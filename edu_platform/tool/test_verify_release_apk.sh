#!/usr/bin/env bash
# Tests the signature check with real signed files: a keystore is generated, a
# jar is signed with it, and the verifier is asked to read the certificate back
# through each of its readers. No Android SDK and no network.
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
verify="$here/verify_release_apk.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

if [ -d /tmp/jdk21/bin ]; then export PATH="/tmp/jdk21/bin:$PATH"; fi
if ! command -v keytool >/dev/null 2>&1 || ! command -v jarsigner >/dev/null 2>&1; then
  printf 'SKIP        no keytool/jarsigner on this machine, so the real-signature test cannot run\n'
  printf '\nRESULT: SKIPPED.\n'
  exit 0
fi

keystore="$work/upload.jks"
keytool -genkeypair -keystore "$keystore" -alias upload -storepass storepass \
  -keypass storepass -dname "CN=Madarek, O=Borhan, C=EG" -keyalg RSA -keysize 2048 \
  -validity 3650 >/dev/null 2>&1

mkdir -p "$work/content"
printf 'pretend this is an apk payload\n' > "$work/content/classes.dex"
( cd "$work/content" && jar cf "$work/madarek.jar" classes.dex ) >/dev/null 2>&1
jarsigner -keystore "$keystore" -storepass storepass -keypass storepass \
  "$work/madarek.jar" upload >/dev/null 2>&1
apk="$work/madarek.jar"

real_digest="$(keytool -printcert -jarfile "$apk" 2>/dev/null \
  | sed -n 's/^[[:space:]]*SHA256: //p' | head -1 | tr -d ':' | tr 'A-F' 'a-f')"
if [ -z "$real_digest" ]; then
  printf 'WRONG       could not read the certificate of the jar this test just signed\n'
  exit 1
fi
other_digest="ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"

# A fake apksigner, for the cases about what happens when that tool misbehaves.
mkdir -p "$work/bin"
cat > "$work/bin/apksigner-fails" <<'SIGNER'
#!/usr/bin/env bash
echo "ERROR: Failed to load signer from the apk" >&2
exit 1
SIGNER
cat > "$work/bin/apksigner-good" <<SIGNER
#!/usr/bin/env bash
echo "Signer #1 certificate SHA-256 digest: $real_digest"
SIGNER
chmod +x "$work/bin/apksigner-fails" "$work/bin/apksigner-good"

failures=0
last_output=""
expect() { # name, want-exit, then command
  local name="$1" want="$2"; shift 2
  "$@" >"$work/out" 2>&1
  local got=$?
  last_output="$(cat "$work/out")"
  if [ "$got" -eq "$want" ]; then
    printf 'OK          %s\n' "$name"
  else
    printf 'WRONG       %s (exit %s, wanted %s)\n' "$name" "$got" "$want"
    printf '            %s\n' "$(printf '%s' "$last_output" | tr '\n' ' ' | cut -c1-300)"
    failures=$((failures + 1))
  fi
}
contains() { # name, needle
  if printf '%s' "$last_output" | grep -qF -- "$2"; then
    printf 'OK          %s\n' "$1"
  else
    printf 'WRONG       %s (output did not contain: %s)\n' "$1" "$2"
    printf '            %s\n' "$(printf '%s' "$last_output" | tr '\n' ' ' | cut -c1-300)"
    failures=$((failures + 1))
  fi
}

# 1. the honest case, through keytool, with no apksigner at all
APKSIGNER="$work/bin/none" expect 'a correctly signed file passes without apksigner' 0 \
  bash "$verify" "$apk" "$real_digest"

# 2. a digest written the way a person copies it
upper="$(printf '%s' "$real_digest" | tr 'a-f' 'A-F' | sed 's/../&:/g; s/:$//')"
APKSIGNER="$work/bin/none" expect 'a digest with colons and capitals still passes' 0 \
  bash "$verify" "$apk" "$upper"

# 3. the debug-key case this exists for
APKSIGNER="$work/bin/none" expect 'the wrong certificate is refused' 1 \
  bash "$verify" "$apk" "$other_digest"
contains 'the refusal names the certificate it found' "$real_digest"

# 4. apksigner failing must not hide its reason, and must not stop the other readers
APKSIGNER="$work/bin/apksigner-fails" expect 'a failing apksigner still lets keytool decide' 0 \
  bash "$verify" "$apk" "$real_digest"

APKSIGNER="$work/bin/apksigner-fails" expect 'a failing apksigner is reported when nothing matches' 1 \
  bash "$verify" "$apk" "$other_digest"
contains 'the apksigner error is printed, not swallowed' 'Failed to load signer from the apk'

# 5. a good apksigner alone is enough
APKSIGNER="$work/bin/apksigner-good" expect 'apksigner alone can satisfy the check' 0 \
  bash "$verify" "$apk" "$real_digest"

# 6. the loud failures
APKSIGNER="$work/bin/none" expect 'an unset expected digest is refused' 1 \
  bash "$verify" "$apk" ""
APKSIGNER="$work/bin/none" expect 'a missing APK is refused' 1 \
  bash "$verify" "$work/nothing.apk" "$real_digest"
printf 'this file is not signed at all\n' > "$work/unsigned.jar"
APKSIGNER="$work/bin/apksigner-fails" expect 'an unsigned file is refused' 1 \
  bash "$verify" "$work/unsigned.jar" "$real_digest"
contains 'the refusal explains that nothing could be read' 'no reader could read a certificate'

if [ "$failures" -ne 0 ]; then
  printf '\nRESULT: FAILED. %s case(s) wrong.\n' "$failures"
  exit 1
fi
printf '\nRESULT: PASSED. Only the release certificate can be published, and every refusal says why.\n'
