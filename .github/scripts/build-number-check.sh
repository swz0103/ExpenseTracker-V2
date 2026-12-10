#!/usr/bin/env bash
# The build number is above the latest release's (android.yml, `build`):
# a build number not above the published one would be refused by every
# phone (UpdateGate.kt: NOT_NEWER), silently. With MAIN=true (a validated
# push to main) it fails; otherwise (a pull request, a manual run) it only
# warns. With no release yet any number goes. When no release kept names
# a build (latest-build.sh), main fails too: the check cannot be made.
#
# Usage: build-number-check.sh BUILD   (env: MAIN, GITHUB_REPOSITORY,
# RUNNER_TEMP; BUILD_BASE and GITHUB_RUN_NUMBER for the message)
set -euo pipefail
# shellcheck source=latest-build.sh
source "$(dirname "${BASH_SOURCE[0]}")/latest-build.sh"
raw="$1"
problem() {
  if [ "${MAIN:-false}" = true ]; then echo "::error::$1"; exit 1; fi
  echo "::warning::$1"
  exit 0
}
if ! base10 "$raw"; then
  problem "Not a build number: '$(safe_text "$raw")'."
fi
build="$BASE10"
status=0
latest_build "$GITHUB_REPOSITORY" "$RUNNER_TEMP/latest" || status=$?
if [ "$status" = 1 ]; then
  problem 'The latest release could not be read, so whether this build number is newer is not known. Re-run the job.'
elif [ "$status" != 0 ]; then
  problem "No release kept names a build that can be compared, so whether build $build is newer is not known."
fi
if [ -z "$LATEST_TAG" ]; then
  echo "No release yet: build $build."
  exit 0
fi
if (( build <= LATEST_BUILD )); then
  problem "Build $build (BUILD_BASE ${BUILD_BASE:-?} + run ${GITHUB_RUN_NUMBER:-?}) is not above $(safe_text "$LATEST_FROM")'s build $LATEST_BUILD: phones would refuse it. The run number restarted (the workflow renamed or recreated?): raise BUILD_BASE in android.yml."
fi
echo "Build $build is above $(safe_text "$LATEST_FROM")'s build $LATEST_BUILD."
