#!/usr/bin/env bash
# Keeps the newest KEEP releases (android.yml, `publish`, TST-06): each
# stays with its APK, so a version gone wrong can be rolled back to one
# before; older releases are deleted, their tags kept (the code behind
# each version: gh is not asked to clean them up). Newest by version number; the release
# marked the latest is never deleted, nor a draft (one being made), nor a
# release whose tag is not a version. With the latest or the list
# unreadable, nothing is deleted.
#
# Usage: keep-releases.sh   (env: KEEP, GITHUB_REPOSITORY, RUNNER_TEMP)
set -euo pipefail
repo="$GITHUB_REPOSITORY"
keep="${KEEP:?}"
if ! latest="$(gh api "repos/$repo/releases/latest" --jq .tag_name)" || [ -z "$latest" ]; then
  echo "::warning::The latest release could not be read: no release is deleted this time."
  exit 0
fi
if ! gh api --paginate "repos/$repo/releases" \
    --jq '.[] | select(.draft | not) | .tag_name' > "$RUNNER_TEMP/releases-all.txt"; then
  echo "::warning::The releases could not be listed: none is deleted this time."
  exit 0
fi
{ grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' "$RUNNER_TEMP/releases-all.txt" || true; } |
  sort -V -r > "$RUNNER_TEMP/releases.txt"
tail -n +$((keep + 1)) "$RUNNER_TEMP/releases.txt" | while read -r old; do
  if [ "$old" = "$latest" ]; then continue; fi
  echo "Deleting the release $old (its tag stays)."
  gh release delete "$old" --repo "$repo" --yes
done
echo "Kept: $(head -n "$keep" "$RUNNER_TEMP/releases.txt" | paste -sd ' ')"
