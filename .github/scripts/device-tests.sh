#!/usr/bin/env bash
# Runs the Android device tests on the running emulator: $1 is the app's
# APK, $2 the tests', $3 the app's id. Fails with what `am instrument`
# printed unless it ran tests and all of them passed. Not Gradle's
# connected...AndroidTest, which streams both APKs and drops the option
# not to (AGP 9.5.3), so an Android 7 leaves it waiting for ever. Used by
# android-versions.yml. Env: PATIENCE, as in update-check.sh, and RUN, the
# seconds the tests may take (600).
set -uo pipefail
app="${1:?the app APK}" tests="${2:?the tests APK}" id="${3:?its application id}"
put() {
  timeout "${PATIENCE:-180}" adb install --no-streaming -r -t "$@" || {
    echo "::error::The device tests could not be installed."
    exit 1
  }
}
put "$app"
put -g "$tests"
said=$(timeout "${RUN:-600}" adb shell am instrument -w \
  "$id.test/androidx.test.runner.AndroidJUnitRunner" 2>&1)
ended=$?
printf '%s\n' "$said"
# It ends well whatever the tests did: only its words tell.
if [ "$ended" -ne 0 ] || ! grep -qE '^OK \([1-9][0-9]* tests?\)' <<< "$said"; then
  echo "::error::The device tests did not pass."
  exit 1
fi
