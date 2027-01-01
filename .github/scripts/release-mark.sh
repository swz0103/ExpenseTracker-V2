#!/usr/bin/env bash
# Whether the release being published is marked the latest (android.yml,
# `publish`): only when its build is newer than the latest
# release's, since two runs can reach `publish` in either order (one
# re-run, or approved late where signing waits for an approval) and an
# older version marked the latest would roll the update feed back. With
# no release yet this one is the latest. A failure to read the latest
# fails, so the step can be re-run rather than mark it unchecked;
# so does a latest release with no build when no other release kept
# names one (latest-build.sh): a lower build is never marked the latest.
#
# Usage: release-mark.sh BUILD TAG OUT   (env: GITHUB_REPOSITORY,
# RUNNER_TEMP). Writes `--latest` or `--latest=false` to OUT.
set -euo pipefail
# shellcheck source=latest-build.sh
source "$(dirname "${BASH_SOURCE[0]}")/latest-build.sh"
raw="$1" tag="$2" out="$3"
if ! base10 "$raw"; then
  echo "::error::Not a build number: '$(safe_text "$raw")'."
  exit 1
fi
build="$BASE10"
status=0
latest_build "$GITHUB_REPOSITORY" "$RUNNER_TEMP/latest" || status=$?
if [ "$status" = 1 ]; then
  echo "::error::The latest release could not be read, so whether $(safe_text "$tag") is newer is not known. Re-run the job."
  exit 1
elif [ "$status" != 0 ]; then
  echo "::error::No release kept names a build that can be compared, so whether $(safe_text "$tag") is newer is not known."
  exit 1
fi
if [ -z "$LATEST_TAG" ]; then
  echo "No release is the latest yet."
fi
if (( build > LATEST_BUILD )); then
  echo --latest > "$out"
else
  echo --latest=false > "$out"
  echo "Build $build is not newer than $(safe_text "$LATEST_FROM")'s build $LATEST_BUILD: $(safe_text "$tag") is published but not marked the latest."
fi
