#!/usr/bin/env bash
# The tag of the version people have while $1 is being made: the highest
# `vX.Y.Z` of origin below it. Used by android-versions.yml.
set -euo pipefail
version="${1:?the version being made}"
before="$({
  git ls-remote --tags --refs origin 'v*' | sed 's#.*refs/tags/##' |
    grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' || true
  echo "v$version"
} | sort -V -u | grep -B1 -Fx "v$version" | head -n 1)"
if [ "$before" = "v$version" ]; then
  echo "::error::No version is tagged below $version." >&2
  exit 1
fi
echo "$before"
