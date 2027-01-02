#!/usr/bin/env bash
# Updates the app on the running emulator as a phone does: installs $1,
# lets it make a book and keep it, installs $2 over it, and checks that the
# new version opens the same book. $3 is their application id: the test
# app's (lib/main_dev.dart), which makes up a book as it is first opened,
# so nothing has to be tapped. Both are signed with one key.
# Used by android-versions.yml.
#
# What the app shows is not read. Left for the home screen it writes a copy
# of the book for Android's own backup whenever there is none (LedgerFolder
# .cloudCopy), and a backup opens with a header anyone can read: whose book
# it is and how many records it holds (docs/architecture/backup-format.md).
# A copy written by the new version after the old one's was taken away
# means the key in the Keystore still opened the book, and every record of
# it was read.
#
# Needs an emulator that lets adb be root (google_apis, not
# google_apis_playstore). Env: RUNNER_TEMP; PAUSE, seconds an opening is
# given (20), TRIES, how often a copy is waited for (3), and PATIENCE, the
# seconds an install may take (180). None is streamed, as adb does by
# itself: Android 7 often leaves it waiting for ever (in a trial 5 phones
# of 6 within 60 updates; none of 6 within 214 once the app was copied).
set -uo pipefail
old="${1:?the APK before}" new="${2:?the APK after}" app="${3:?its application id}"
pause="${PAUSE:-20}" tries="${TRIES:-3}"
kept="/data/data/$app/files/cloud"

fail() {
  echo "::error::$1"
  adb logcat -d -b crash | tail -50
  adb logcat -d | grep -E 'AndroidRuntime|flutter' | tail -100
  exit 1
}

# book WHEN OUT: opens the app, leaves it, and writes the header of the
# copy it kept, its keys' id read out of it, to OUT.
book() {
  local name='' try
  adb logcat -c
  for ((try = 1; try <= tries; try++)); do
    adb shell monkey -p "$app" -c android.intent.category.LAUNCHER 1 > /dev/null
    sleep "$pause"
    if ! adb shell pidof "$app" > /dev/null || adb logcat -d -b crash | grep -q "$app"; then
      fail "The app stopped $1."
    fi
    adb shell input keyevent KEYCODE_HOME
    sleep "$pause"
    name="$(adb shell "ls $kept" 2> /dev/null | tr -d '\r' | head -n 1)"
    [ -n "$name" ] && break
  done
  [ -n "$name" ] || fail "The app kept no copy of its book $1: it did not open one."
  adb exec-out "cat $kept/*" > "$2.etbk"
  python3 -I - "$2.etbk" > "$2" <<'PY' || fail "The copy kept $1 cannot be read."
import json, sys
data = open(sys.argv[1], 'rb').read()
assert data[:8] == b'ETV2BK3\n', data[:8]
header = json.loads(data[12:12 + int.from_bytes(data[8:12], 'big')])
print(json.dumps({
    'keys': json.loads(header['keyring'])['id'],
    'history': header['backupId'].split('~')[-1],
    'revision': header['revision'],
    'rows': header['rows'],
}))
PY
  echo "The book $1: $(cat "$2")"
}

adb root > /dev/null
adb wait-for-device
timeout "${PATIENCE:-180}" adb install --no-streaming "$old" || fail 'The version before could not be installed.'
book 'before the update' "$RUNNER_TEMP/book-before.json"
adb shell "rm $kept/*" || fail 'The copy kept before the update could not be taken away.'
timeout "${PATIENCE:-180}" adb install --no-streaming -r "$new" || fail 'The new version could not be installed over the one before.'
book 'after the update' "$RUNNER_TEMP/book-after.json"
# The app may have added records of its own since (a close fetched, a
# recurring item booked), never taken one away.
jq -e -n --slurpfile a "$RUNNER_TEMP/book-before.json" --slurpfile b "$RUNNER_TEMP/book-after.json" \
  '$a[0].keys == $b[0].keys and $a[0].history == $b[0].history
   and $b[0].revision >= $a[0].revision and $b[0].rows >= $a[0].rows and $a[0].rows > 0' > /dev/null ||
  fail 'The book after the update is not the one from before.'
echo 'The new version opens the book the version before kept.'
