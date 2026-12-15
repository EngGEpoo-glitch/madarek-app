#!/usr/bin/env bash
# Runs every rules test file inside one emulator session.
#
# This is the only way these tests mean anything: each file talks to the
# Firestore and Storage emulators, and outside `firebase emulators:exec` there
# is no emulator to talk to, so a bare `node file.test.mjs` fails no matter what
# the rules say. The workflow and `npm test` both call this script, so the two
# cannot drift apart again.
#
# A failing file does not stop the rest: the whole picture is more useful than
# the first red line, and the exit code still fails the job.
set -u

status=0
ran=0
for file in *.test.mjs; do
  ran=$((ran + 1))
  echo "::group::$file"
  if node "$file"; then
    echo "::endgroup::"
  else
    echo "::endgroup::"
    echo "::error file=$file::rules test failed"
    status=1
  fi
done

echo "Ran $ran rules test files."
if [ "$status" -ne 0 ]; then
  echo "At least one rules test file failed."
fi
exit "$status"
