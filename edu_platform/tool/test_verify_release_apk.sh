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

# A file with no signature at all, used by the readers that must fail.
printf 'this file is not signed at all\n' > "$work/unsigned.jar"

# A fake apksigner, for the cases about what happens when that tool misbehaves,
# and for the output shapes real build-tools print.
mkdir -p "$work/bin" "$work/fixtures"
cat > "$work/bin/apksigner-fails" <<'SIGNER'
#!/usr/bin/env bash
echo "ERROR: Failed to load signer from the apk" >&2
exit 1
SIGNER
cat > "$work/bin/apksigner-fixture" <<'SIGNER'
#!/usr/bin/env bash
cat "${APKSIGNER_FIXTURE:?}"
exit "${APKSIGNER_EXIT:-0}"
SIGNER
chmod +x "$work/bin/apksigner-fails" "$work/bin/apksigner-fixture"

# The shape build-tools 36 and older print.
cat > "$work/fixtures/signer-1.txt" <<FIXTURE
Signer #1 certificate DN: CN=Madarek, O=Madarek, C=EG
Signer #1 certificate SHA-256 digest: $real_digest
Signer #1 certificate SHA-1 digest: 0123456789abcdef0123456789abcdef01234567
Signer #1 certificate MD5 digest: 0123456789abcdef0123456789abcdef
FIXTURE

# The shape build-tools 37 prints, which is what the CI runner produced and what
# the first parser could not read.
cat > "$work/fixtures/v2-signer.txt" <<FIXTURE
Verifies
Verified using v1 scheme (JAR signing): false
Verified using v2 scheme (APK Signature Scheme v2): true
Number of signers: 1
V2 Signer: certificate DN: CN=Madarek, O=Madarek, C=EG
V2 Signer: certificate SHA-256 digest: $real_digest
V2 Signer: certificate SHA-1 digest: 0123456789abcdef0123456789abcdef01234567
FIXTURE

cat > "$work/fixtures/v3-signer.txt" <<FIXTURE
V3 Signer: certificate DN: CN=Madarek, O=Madarek, C=EG
V3 Signer: certificate SHA-256 digest: $real_digest
FIXTURE

# Two signers, and the expected certificate is the second one.
cat > "$work/fixtures/two-signers.txt" <<FIXTURE
V2 Signer: certificate DN: CN=Somebody else
V2 Signer: certificate SHA-256 digest: $other_digest
V2 Signer: certificate DN: CN=Madarek
V2 Signer: certificate SHA-256 digest: $real_digest
FIXTURE

# A run that printed no digest at all.
cat > "$work/fixtures/no-digest.txt" <<FIXTURE
V2 Signer: certificate DN: CN=Madarek, O=Madarek, C=EG
V2 Signer: certificate SHA-1 digest: 0123456789abcdef0123456789abcdef01234567
FIXTURE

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

# 5. the output shapes real build-tools print. This is the regression that took
# a build down: build-tools 37 moved the prefix from "Signer #1" to "V2 Signer".
APKSIGNER="$work/bin/apksigner-fixture" APKSIGNER_FIXTURE="$work/fixtures/signer-1.txt" \
  expect 'build-tools 36 and older (Signer #1) are read' 0 bash "$verify" "$apk" "$real_digest"

APKSIGNER="$work/bin/apksigner-fixture" APKSIGNER_FIXTURE="$work/fixtures/v2-signer.txt" \
  expect 'build-tools 37 (V2 Signer) is read' 0 bash "$verify" "$apk" "$real_digest"

APKSIGNER="$work/bin/apksigner-fixture" APKSIGNER_FIXTURE="$work/fixtures/v3-signer.txt" \
  expect 'a v3 signature (V3 Signer) is read' 0 bash "$verify" "$apk" "$real_digest"

APKSIGNER="$work/bin/apksigner-fixture" APKSIGNER_FIXTURE="$work/fixtures/two-signers.txt" \
  expect 'every digest found is compared, so the second signer can match' 0 bash "$verify" "$apk" "$real_digest"

# No reader can answer here: the file carries no signature, and apksigner's
# output has no digest line either. The refusal has to say both.
APKSIGNER="$work/bin/apksigner-fixture" APKSIGNER_FIXTURE="$work/fixtures/no-digest.txt" \
  expect 'a run with no digest line and no other reader is refused' 1 \
  bash "$verify" "$work/unsigned.jar" "$real_digest"
contains 'the refusal says apksigner printed no digest line' 'printed no certificate SHA-256 digest line'

APKSIGNER="$work/bin/apksigner-fixture" APKSIGNER_FIXTURE="$work/fixtures/v2-signer.txt" \
  expect 'the v2 shape is still refused when the certificate is wrong' 1 bash "$verify" "$apk" "$other_digest"

# 6. the loud failures
APKSIGNER="$work/bin/none" expect 'an unset expected digest is refused' 1 \
  bash "$verify" "$apk" ""
APKSIGNER="$work/bin/none" expect 'a missing APK is refused' 1 \
  bash "$verify" "$work/nothing.apk" "$real_digest"
APKSIGNER="$work/bin/apksigner-fails" expect 'an unsigned file is refused' 1 \
  bash "$verify" "$work/unsigned.jar" "$real_digest"
contains 'the refusal explains that nothing could be read' 'no reader could read a certificate'

if [ "$failures" -ne 0 ]; then
  printf '\nRESULT: FAILED. %s case(s) wrong.\n' "$failures"
  exit 1
fi
printf '\nRESULT: PASSED. Only the release certificate can be published, and every refusal says why.\n'
