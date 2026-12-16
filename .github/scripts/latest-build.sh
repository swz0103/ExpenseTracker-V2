# shellcheck shell=bash
# Sourced by build-number-check.sh and release-mark.sh (android.yml): the
# build number a new build must be above, read the same way for both.
#
# latest_build REPO DIR sets LATEST_TAG (empty with no release yet:
# GitHub's 404), LATEST_BUILD (0 with no release) and LATEST_FROM, the
# release LATEST_BUILD is read from. LATEST_BUILD is the highest build of
# the latest release's update.json and of every other version release
# kept that is not a draft, since a phone may already have installed any
# of them: one rolled back to by marking an older release the latest is
# below a newer one kept (review 127 MED-1). A latest release with no
# update.json, or one that names no build (made by hand), adds nothing
# (review 124 MED-1). A build is a base-10 number (leading zeros allowed,
# never octal: review 124 LOW-1).
#
# Returns 0 when known; 1 when GitHub's answer could not be read (stderr
# says why: re-running may mend it); 2 when no release kept names a
# build, or one names a build that is not a number: whether a build is
# newer is then not known, and a person has to look.
#
# Whatever is read from GitHub is printed only through safe_text, so a
# tag or a build cannot carry a workflow command (review 124 LOW-8).

# safe_text TEXT: TEXT with only the characters a tag or a number has, at
# most 64 of them (no newline, no `%0A`, no `::`).
safe_text() {
  printf '%s' "$1" | tr -cd 'A-Za-z0-9._+-' | head -c 64
}

# base10 TEXT: TEXT as a base-10 number in BASE10, or returns 1 when it is
# not one (at most 15 digits, so bash's arithmetic never overflows).
base10() {
  BASE10=''
  [[ "$1" =~ ^[0-9]{1,15}$ ]] || return 1
  BASE10="$((10#$1))"
}

# release_build REPO TAG DIR: the build TAG's update.json names, in
# RELEASE_BUILD (empty when it names none). Returns 1 when it could not be
# downloaded, 2 when the build is not a number.
release_build() {
  local repo="$1" tag="$2" dir="$3" found
  RELEASE_BUILD=''
  rm -f "$dir/update.json"
  if ! gh release download "$tag" --repo "$repo" --pattern update.json \
      --dir "$dir" --clobber; then
    echo "The release $(safe_text "$tag")'s update.json could not be downloaded." >&2
    return 1
  fi
  if ! found="$(jq -r '.build // empty | tostring' "$dir/update.json" 2> /dev/null)"; then
    echo "::warning::The release $(safe_text "$tag")'s update.json cannot be read as JSON with a build."
    return 2
  fi
  if [ -z "$found" ]; then
    return 0
  fi
  if ! base10 "$found"; then
    echo "::warning::The release $(safe_text "$tag")'s update.json names a build that is not a number ('$(safe_text "$found")')."
    return 2
  fi
  RELEASE_BUILD="$BASE10"
}

latest_build() {
  local repo="$1" dir="$2" release tag status
  LATEST_TAG=''
  LATEST_BUILD=0
  LATEST_FROM=''
  mkdir -p "$dir"
  if ! release="$(gh api "repos/$repo/releases/latest" 2> "$dir/error")"; then
    if grep -q 'HTTP 404' "$dir/error"; then
      return 0
    fi
    cat "$dir/error" >&2
    return 1
  fi
  LATEST_TAG="$(jq -r .tag_name <<< "$release")"
  if jq -e '.assets | any(.name == "update.json")' <<< "$release" > /dev/null; then
    status=0
    release_build "$repo" "$LATEST_TAG" "$dir" || status=$?
    if [ "$status" != 0 ]; then return "$status"; fi
    if [ -n "$RELEASE_BUILD" ]; then
      LATEST_BUILD="$RELEASE_BUILD"
      LATEST_FROM="$LATEST_TAG"
    else
      echo "::warning::The latest release $(safe_text "$LATEST_TAG")'s update.json names no build: compared with the other releases kept."
    fi
  else
    echo "::warning::The latest release $(safe_text "$LATEST_TAG") has no update.json: compared with the other releases kept."
  fi
  # Every other version release kept too, even when the latest names a
  # build: one rolled back to (an older release marked the latest by
  # hand) is below a newer one kept, which phones may have installed
  # (review 127 MED-1).
  if ! gh api --paginate "repos/$repo/releases" \
      --jq '.[] | select(.draft | not) | select(any(.assets[]?; .name == "update.json")) | .tag_name' \
      > "$dir/releases.txt" 2> "$dir/error"; then
    cat "$dir/error" >&2
    return 1
  fi
  while read -r tag; do
    if ! [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || [ "$tag" = "$LATEST_TAG" ]; then
      continue
    fi
    status=0
    release_build "$repo" "$tag" "$dir" || status=$?
    if [ "$status" != 0 ]; then return "$status"; fi
    if [ -n "$RELEASE_BUILD" ] && { [ -z "$LATEST_FROM" ] || (( RELEASE_BUILD > LATEST_BUILD )); }; then
      LATEST_BUILD="$RELEASE_BUILD"
      LATEST_FROM="$tag"
    fi
  done < "$dir/releases.txt"
  if [ -z "$LATEST_FROM" ]; then
    echo "::warning::No release kept names a build, so whether a build is newer is not known: give the latest release $(safe_text "$LATEST_TAG") an update.json naming its build, or delete it."
    return 2
  fi
  if [ "$LATEST_FROM" != "$LATEST_TAG" ]; then
    echo "The highest build of the releases kept is $(safe_text "$LATEST_FROM")'s, $LATEST_BUILD, above the latest release $(safe_text "$LATEST_TAG")'s."
  fi
}
