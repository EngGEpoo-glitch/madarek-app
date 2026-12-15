#!/usr/bin/env bash
# Tests the signature check without an Android SDK: a fake apksigner prints the
# digest a case wants, and the verifier is expected to pass or refuse.
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
verify="$here/verify_release_apk.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

good="1a2b3c4d5e6f708192a3b4c5d6e7f8091a2b3c4d5e6f708192a3b4c5d6e7f809"
other="ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"
apk="$work/madarek.apk"
printf 'not really an apk' > "$apk"

fake_signer() { # $1 = digest the fake prints
  local path="$work/apksigner-$1"
  cat > "$path" <<SIGNER
#!/usr/bin/env bash
echo "Signer #1 certificate DN: CN=Madarek"
echo "Signer #1 certificate SHA-256 digest: $1"
SIGNER
  chmod +x "$path"
  printf '%s' "$path"
}

failures=0
expect() { # $1 name, $2 expected exit (0 pass / 1 fail), rest = command
  local name="$1" want="$2"; shift 2
  "$@" >"$work/out" 2>&1
  local got=$?
  if [ "$got" -eq "$want" ]; then
    printf 'OK          %s\n' "$name"
  else
    printf 'WRONG       %s (exit %s, wanted %s)\n' "$name" "$got" "$want"
    failures=$((failures + 1))
  fi
}

APKSIGNER="$(fake_signer "$good")" expect \
  'the release certificate passes' 0 bash "$verify" "$apk" "$good"

APKSIGNER="$(fake_signer "$good")" expect \
  'a digest written with colons and capitals still passes' 0 \
  bash "$verify" "$apk" "1A:2B:3C:4D:5E:6F:70:81:92:A3:B4:C5:D6:E7:F8:09:1A:2B:3C:4D:5E:6F:70:81:92:A3:B4:C5:D6:E7:F8:09"

APKSIGNER="$(fake_signer "$other")" expect \
  'a debug-signed APK is refused' 1 bash "$verify" "$apk" "$good"

APKSIGNER="$(fake_signer "$good")" expect \
  'an unset expected digest is refused' 1 bash "$verify" "$apk" ""

APKSIGNER="$(fake_signer "$good")" expect \
  'a missing APK is refused' 1 bash "$verify" "$work/nothing.apk" "$good"

APKSIGNER="$work/no-such-apksigner" expect \
  'a missing apksigner is refused' 1 bash "$verify" "$apk" "$good"

if [ "$failures" -ne 0 ]; then
  printf '\nRESULT: FAILED. %s case(s) wrong.\n' "$failures"
  exit 1
fi
printf '\nRESULT: PASSED. Only the release certificate can be published.\n'
