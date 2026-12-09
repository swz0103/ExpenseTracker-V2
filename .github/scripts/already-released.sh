#!/usr/bin/env bash
# Whether the version is already released (android.yml, `publish`): a
# release for TAG that is not a draft and has APK on it. A re-run then
# leaves it as it is. A draft is not released, even with the APK on it:
# one left by a run that failed after the upload (release-mark.sh could
# not tell whether it is newer) is finished by the re-run, marked and
# made public, rather than left a draft for good (review 127 MED-2).
# `gh release view` finds a draft by its tag too.
#
# Usage: already-released.sh TAG APK   (env: GITHUB_REPOSITORY).
# Exits 0 when released; 1 when not: no such release, a draft, no APK on
# it, or GitHub's answer not read.
set -uo pipefail
tag="$1" apk="$2"
names="$(gh release view "$tag" --repo "$GITHUB_REPOSITORY" \
  --json isDraft,assets \
  --jq 'select(.isDraft | not) | .assets[].name' 2> /dev/null)" || exit 1
grep -qxF -- "$apk" <<< "$names"
