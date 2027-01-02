#!/usr/bin/env bash
# Signs the APKs given with one key made here and thrown away, so a phone
# takes one of them over another. That two builds of one runner carry the
# same debug key is not so: the second once had a key of its own, made a
# minute after the first's. Used by android-versions.yml.
#
# Usage: sign-alike.sh <apk>...   (env: ANDROID_HOME)
set -euo pipefail
tools="$(ls -d "${ANDROID_HOME:?}"/build-tools/* | sort -V | tail -n 1)"
folder="$(mktemp -d)"
trap 'rm -rf "$folder"' EXIT
# The key of a test app no one installs: its password protects nothing.
keytool -genkeypair -keystore "$folder/key.p12" -storetype PKCS12 \
  -storepass emulator -alias key -dname CN=Emulator \
  -keyalg RSA -keysize 2048 -validity 30 > /dev/null 2>&1
for apk in "$@"; do
  "$tools/apksigner" sign --ks "$folder/key.p12" --ks-key-alias key \
    --ks-pass pass:emulator "$apk"
  "$tools/apksigner" verify --print-certs "$apk" |
    grep 'certificate SHA-256' >> "$folder/signers"
done
if [ "$(wc -l < "$folder/signers")" -ne "$#" ] ||
    [ "$(sort -u "$folder/signers" | wc -l)" -ne 1 ]; then
  echo '::error::The APKs are not signed alike:'
  cat "$folder/signers"
  exit 1
fi
echo "Signed alike: $*"
