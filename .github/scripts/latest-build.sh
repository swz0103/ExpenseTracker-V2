# shellcheck shell=bash
# Sourced by build-number-check.sh and release-mark.sh (android.yml): the
# latest release's tag and build number, read the same way for both.
#
# latest_build REPO DIR sets LATEST_TAG (empty with no release yet:
# GitHub's 404) and LATEST_BUILD, the `build` of its update.json (0 with
# no release). A latest release with no update.json, or one that names
# no build, is warned of and counts as build 0 (review 120 LOW-1): it
# cannot be compared, the app cannot update from it either, and a newer
# release marked the latest is what mends it, so neither the build nor
# the publish stops for it. Any other failure to read returns 1, with
# GitHub's answer on stderr: whether a build is newer is then not known.
latest_build() {
  local repo="$1" dir="$2" release found
  LATEST_TAG=''
  LATEST_BUILD=0
  mkdir -p "$dir"
  if ! release="$(gh api "repos/$repo/releases/latest" 2> "$dir/error")"; then
    if grep -q 'HTTP 404' "$dir/error"; then
      return 0
    fi
    cat "$dir/error" >&2
    return 1
  fi
  LATEST_TAG="$(jq -r .tag_name <<< "$release")"
  if ! jq -e '.assets | any(.name == "update.json")' <<< "$release" > /dev/null; then
    echo "::warning::The latest release $LATEST_TAG has no update.json: taken as build 0."
    return 0
  fi
  rm -f "$dir/update.json"
  if ! gh release download "$LATEST_TAG" --repo "$repo" --pattern update.json \
      --dir "$dir" --clobber; then
    echo "The latest release $LATEST_TAG's update.json could not be downloaded." >&2
    return 1
  fi
  found="$(jq -r '.build // empty' "$dir/update.json" 2> /dev/null || true)"
  if [[ "$found" =~ ^[0-9]+$ ]]; then
    LATEST_BUILD="$found"
  else
    echo "::warning::The latest release $LATEST_TAG's update.json names no build ('$found'): taken as build 0."
  fi
}
