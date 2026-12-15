#!/usr/bin/env bash
# Writes the release keystore and key.properties, or stops the build.
#
# The failure this exists for: with no keystore secret the old step printed a
# friendly note and exited 0, so the workflow went on to build a release signed
# with the debug key and publish it as the latest release. That APK installs on a
# fresh phone and can never install over the copy students already have.
#
# Usage: prepare_release_signing.sh [android-dir]   (default: android)
# Needs KEYSTORE_BASE64, STORE_PASSWORD, KEY_ALIAS, KEY_PASSWORD.
set -euo pipefail

android="${1:-android}"

missing=""
[ -n "${KEYSTORE_BASE64:-}" ] || missing="$missing ANDROID_KEYSTORE_BASE64"
[ -n "${STORE_PASSWORD:-}" ] || missing="$missing ANDROID_STORE_PASSWORD"
[ -n "${KEY_ALIAS:-}" ] || missing="$missing ANDROID_KEY_ALIAS"
[ -n "${KEY_PASSWORD:-}" ] || missing="$missing ANDROID_KEY_PASSWORD"
if [ -n "$missing" ]; then
  echo "::error::the release signing secrets are missing:$missing. A release build without them would be signed with the debug key and could never install over the app students already have, so this build stops here."
  exit 1
fi

mkdir -p "$android/app"
printf '%s' "$KEYSTORE_BASE64" | base64 -d > "$android/app/upload-keystore.jks"
if [ ! -s "$android/app/upload-keystore.jks" ]; then
  echo "::error::ANDROID_KEYSTORE_BASE64 decoded to an empty file, so it is not a keystore"
  exit 1
fi

{
  echo "storeFile=upload-keystore.jks"
  echo "storePassword=$STORE_PASSWORD"
  echo "keyAlias=$KEY_ALIAS"
  echo "keyPassword=$KEY_PASSWORD"
} > "$android/key.properties"

echo "the release keystore is in place"
