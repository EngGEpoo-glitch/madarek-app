#!/usr/bin/env bash
# The release step signs version.json and then verifies its own signature before
# anything is published, and both of those need a value that only the step's own
# environment can give them. On 16 December the step was written without either
# one, so the release died at "MANIFEST_SIGNING_KEY is not set" and no build was
# published. This checks the workflow itself, so the step cannot lose the two
# values again without a red build.
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
workflow="$here/../../.github/workflows/android-apk.yml"

if [ ! -f "$workflow" ]; then
  printf 'WRONG       no workflow at %s\n' "$workflow"
  exit 1
fi

# The step's own block: from its name to the next step that starts at the same
# indentation.
block="$(awk '
  /^      - name: Publish the release/ { inside = 1 }
  inside && /^      - name: / && !/Publish the release/ { inside = 0 }
  inside { print }
' "$workflow")"

if [ -z "$block" ]; then
  printf 'WRONG       the workflow has no "Publish the release" step\n'
  exit 1
fi

fail=0
check() {
  local what="$1" needle="$2"
  if printf '%s\n' "$block" | grep -Fq -- "$needle"; then
    printf 'OK          %s\n' "$what"
  else
    printf 'WRONG       %s\n' "$what"
    fail=1
  fi
}

check "the publish step gets the signing key from the secret" \
  'MANIFEST_SIGNING_KEY: ${{ secrets.MANIFEST_SIGNING_KEY }}'
check "the publish step gets the pinned key from the variable" \
  'MANIFEST_PUBLIC_KEY: ${{ vars.MANIFEST_PUBLIC_KEY }}'
check "the publish step signs the manifest" 'tool/sign_manifest.dart'
check "the publish step verifies the manifest before publishing" 'tool/verify_signed_manifest.dart'

# Both builds record the certificate they were signed with, so the update flow
# can tell a normal update from one Android will refuse to install over this
# build.
for flavour in debug release; do
  # The release step builds three APKs (universal + per-ABI), so its name is
  # plural; the debug step still builds one.
  step_name="Build $flavour APK"
  [ "$flavour" = release ] && step_name="Build release APKs"
  build_block="$(awk -v name="$step_name" '
    $0 == "      - name: " name { inside = 1 }
    inside && /^      - name: / && $0 != "      - name: " name { inside = 0 }
    inside { print }
  ' "$workflow")"
  if [ -z "$build_block" ]; then
    printf 'WRONG       the workflow has no "%s" step\n' "$step_name"
    fail=1
  elif printf '%s\n' "$build_block" | grep -Fq -- '--dart-define=BUILD_CERT_SHA256=${{ vars.RELEASE_CERT_SHA256 }}'; then
    printf 'OK          the %s build records the certificate it is signed with\n' "$flavour"
  else
    printf 'WRONG       the %s build does not pass BUILD_CERT_SHA256\n' "$flavour"
    fail=1
  fi
done

# The gate itself, run both ways: it must stop the build with a value missing,
# and it must let it through when both are there.
gate="$(awk '
  /^      - name: Refuse a build without the pinned keys/ { inside = 1 }
  inside && /^      - name: / && !/Refuse a build without the pinned keys/ { inside = 0 }
  inside { print }
' "$workflow" | sed -n '/^        run: |/,$p' | sed '1d' | sed 's/^          //')"

if [ -z "$gate" ]; then
  printf 'WRONG       the workflow has no "Refuse a build without the pinned keys" step\n'
  fail=1
else
  if ( MANIFEST_PUBLIC_KEY="" RELEASE_CERT_SHA256="aa" bash -c "$gate" ) >/dev/null 2>&1; then
    printf 'WRONG       the gate lets a build through with no MANIFEST_PUBLIC_KEY\n'
    fail=1
  else
    printf 'OK          the gate stops a build with no MANIFEST_PUBLIC_KEY\n'
  fi
  if ( MANIFEST_PUBLIC_KEY="bb" RELEASE_CERT_SHA256="" bash -c "$gate" ) >/dev/null 2>&1; then
    printf 'WRONG       the gate lets a build through with no RELEASE_CERT_SHA256\n'
    fail=1
  else
    printf 'OK          the gate stops a build with no RELEASE_CERT_SHA256\n'
  fi
  if ( MANIFEST_PUBLIC_KEY="bb" RELEASE_CERT_SHA256="aa" bash -c "$gate" ) >/dev/null 2>&1; then
    printf 'OK          the gate lets a build through when both values are there\n'
  else
    printf 'WRONG       the gate stops a build that has both values\n'
    fail=1
  fi
fi

if [ "$fail" -ne 0 ]; then
  printf '\nRESULT: FAILED.\n'
  exit 1
fi
printf '\nRESULT: PASSED.\n'
