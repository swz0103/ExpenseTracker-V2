#!/usr/bin/env bash
# Puts a stand-in before the SDK's adb that does not wait for ever for the
# short questions the emulator runner asks while a phone starts. Android 7
# stopped answering about 42 s into its start, twice out of two: the call
# under way, getprop once and input once, never came back, and the runner
# sets it no limit. Such a call is given WAIT seconds (20) and, when they
# are over, asked again on a new connection, three times in all. Every
# other call of adb is passed on as it is.
# Run once by android-versions.yml, before the emulator is started.
#
# Usage: patient-adb.sh   (env: ANDROID_HOME)
set -euo pipefail
tools="${ANDROID_HOME:?}/platform-tools"
[ -e "$tools/adb.real" ] || mv "$tools/adb" "$tools/adb.real"
cat > "$tools/adb" <<'ADB'
#!/usr/bin/env bash
real="$(dirname "$(readlink -f "$0")")/adb.real"
case "$*" in
  *' shell getprop '* | *' shell input '* | *' shell settings '*) ;;
  *) exec "$real" "$@" ;;
esac
for try in 1 2 3; do
  code=0
  timeout "${WAIT:-20}" "$real" "$@" || code=$?
  [ "$code" -eq 124 ] || exit "$code"
  echo "No answer, try $try: adb $*" >&2
  # The server holds on to the connection that died; a new one finds the
  # emulator again, offline at first ($1 $2: -s and its name).
  timeout 20 "$real" kill-server || true
  timeout 60 "$real" "$1" "$2" wait-for-device || true
done
exit 124
ADB
chmod +x "$tools/adb"
