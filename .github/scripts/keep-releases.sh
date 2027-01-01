#!/usr/bin/env bash
# Keeps the releases a phone may want to go back to (android.yml,
# `publish`): every one published in the last KEEP_DAYS days, and never
# fewer than the newest KEEP. A count alone is no promise: several
# versions can come out in a day, and the one a phone had the day before
# would be gone. Each stays with its APK; the others are deleted, their
# tags kept (the code behind each version: gh is not asked to clean them
# up). Newest by version number; the release marked the latest is never
# deleted, nor a draft (one being made), nor a release whose tag is not a
# version or whose day is not known. With the latest or the list
# unreadable, nothing is deleted.
#
# Usage: keep-releases.sh
#   (env: KEEP, KEEP_DAYS, GITHUB_REPOSITORY, RUNNER_TEMP)
set -euo pipefail
repo="$GITHUB_REPOSITORY"
keep="${KEEP:?}"
days="${KEEP_DAYS:?}"
# As GitHub writes a time, so the two compare as text.
since="$(date -u -d "$days days ago" +%Y-%m-%dT%H:%M:%SZ)"
if ! latest="$(gh api "repos/$repo/releases/latest" --jq .tag_name)" || [ -z "$latest" ]; then
  echo "::warning::The latest release could not be read: no release is deleted this time."
  exit 0
fi
if ! gh api --paginate "repos/$repo/releases" \
    --jq '.[] | select(.draft | not) | "\(.tag_name) \(.published_at // "")"' \
    > "$RUNNER_TEMP/releases-all.txt"; then
  echo "::warning::The releases could not be listed: none is deleted this time."
  exit 0
fi
{ grep -E '^v[0-9]+\.[0-9]+\.[0-9]+ ' "$RUNNER_TEMP/releases-all.txt" || true; } |
  sort -V -r > "$RUNNER_TEMP/releases.txt"
kept=()
place=0
while read -r tag published; do
  place=$((place + 1))
  if (( place <= keep )) || [ "$tag" = "$latest" ] ||
      [ -z "$published" ] || [[ ! "$published" < "$since" ]]; then
    kept+=("$tag")
    continue
  fi
  echo "Deleting the release $tag, published $published (its tag stays)."
  # Given no input of its own, gh would take the rest of the list.
  gh release delete "$tag" --repo "$repo" --yes < /dev/null
done < "$RUNNER_TEMP/releases.txt"
echo "Kept: ${kept[*]}"
