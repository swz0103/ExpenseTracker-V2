#!/usr/bin/env bash
# Says how the nightly mutation run went where it is seen (mutation.yml,
# `alarm`): six nights failed in a row on main and nobody knew.
#
#   failed  opens the issue titled $TITLE, or comments on it when it is
#           open already, with the run and the jobs that failed;
#   passed  comments on the open issue, if any, and closes it.
#
# Either way the outcome goes to the run's summary too. An issue that
# cannot be opened or commented on fails the step, so the alarm itself
# never fails without a word. Only GITHUB_TOKEN is needed (issues: write;
# actions: read for the jobs, which are left out when unreadable).
#
# Usage: mutation-alarm.sh failed|passed
#   (env: GITHUB_REPOSITORY, RUN_ID, RUN_URL; GITHUB_STEP_SUMMARY if set)
set -euo pipefail
result="${1:?failed or passed}"
repo="${GITHUB_REPOSITORY:?}"
run_url="${RUN_URL:?}"
run_id="${RUN_ID:?}"
title='Nightly mutation score failed'
summary="${GITHUB_STEP_SUMMARY:-/dev/null}"

case "$result" in
  failed|passed) ;;
  *) echo "::error::mutation-alarm.sh: unknown result $result" >&2; exit 2 ;;
esac

# The open issue with the title, if any: the lowest number, so a second one
# opened by hand is not the one kept up to date.
issue="$(gh api --paginate "repos/$repo/issues?state=open&per_page=100" \
  --jq ".[] | select(.pull_request == null) | select(.title == \"$title\") | .number" |
  sort -n | head -n 1)"

if [ "$result" = passed ]; then
  echo "The nightly mutation run passed: $run_url" >> "$summary"
  if [ -n "$issue" ]; then
    gh api "repos/$repo/issues/$issue/comments" \
      -f body="Passed again: $run_url" > /dev/null
    gh api -X PATCH "repos/$repo/issues/$issue" -f state=closed > /dev/null
    echo "Closed #$issue: the nightly mutation run passes again."
  fi
  exit 0
fi

failed_jobs=''
if jobs="$(gh api --paginate "repos/$repo/actions/runs/$run_id/jobs" \
    --jq '.jobs[] | select(.conclusion == "failure" or .conclusion == "cancelled" or .conclusion == "timed_out") | "- \(.name): \(.conclusion)"')"; then
  failed_jobs="$jobs"
fi
body="The nightly mutation run failed: $run_url

${failed_jobs:-(the jobs could not be read: see the run)}

Each failing area lists the mutants that survived (\`survived: ...\`) and
any \`::error::\` in its log; the results are kept as the run's
\`mutation-<area>\` artifacts. See tooling/mutation/README.md for what to do
with a survivor: a test that kills it, a fix, or a reason in EQUIVALENT.
\`tables\` fails 60 days before a holiday table built in runs out: its log
names the file to add the next year to."

{
  echo "## The nightly mutation run failed"
  echo
  echo "${failed_jobs:-(the jobs could not be read)}"
} >> "$summary"

if [ -n "$issue" ]; then
  gh api "repos/$repo/issues/$issue/comments" -f body="Failed again. $body" > /dev/null
  echo "::error::The nightly mutation run failed: commented on #$issue."
else
  number="$(gh api "repos/$repo/issues" -f title="$title" -f body="$body" --jq .number)"
  echo "::error::The nightly mutation run failed: opened #$number."
fi
