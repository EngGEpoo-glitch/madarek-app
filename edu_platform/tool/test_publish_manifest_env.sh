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

if [ "$fail" -ne 0 ]; then
  printf '\nRESULT: FAILED.\n'
  exit 1
fi
printf '\nRESULT: PASSED.\n'
