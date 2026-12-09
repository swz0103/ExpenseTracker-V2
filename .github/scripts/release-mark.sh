#!/usr/bin/env bash
# Whether the release being published is marked the latest (android.yml,
# `publish`, review 56): only when its build is newer than the latest
# release's, since two sign approvals can come in either order and an
# older version marked the latest would roll the update feed back. With
# no release yet this one is the latest. A failure to read the latest
# fails, so the step can be re-run rather than mark it unchecked (review
# 60).
#
# Usage: release-mark.sh BUILD TAG OUT   (env: GITHUB_REPOSITORY,
# RUNNER_TEMP). Writes `--latest` or `--latest=false` to OUT.
set -euo pipefail
# shellcheck source=latest-build.sh
source "$(dirname "${BASH_SOURCE[0]}")/latest-build.sh"
build="$1" tag="$2" out="$3"
if ! [[ "$build" =~ ^[0-9]+$ ]]; then
  echo "::error::Not a build number: '$build'."
  exit 1
fi
if ! latest_build "$GITHUB_REPOSITORY" "$RUNNER_TEMP/latest"; then
  echo "::error::The latest release could not be read, so whether $tag is newer is not known. Re-run the job."
  exit 1
fi
if [ -z "$LATEST_TAG" ]; then
  echo "No release is the latest yet."
fi
if (( build > LATEST_BUILD )); then
  echo --latest > "$out"
else
  echo --latest=false > "$out"
  echo "Build $build is not newer than the latest release's build $LATEST_BUILD: $tag is published but not marked the latest."
fi
