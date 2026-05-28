#!/usr/bin/env bash
# Generate the morning handoff SUMMARY.md from tasks.json + the journal + git.
# Runnable any time (e.g. when you say "I'm awake") and at the end of every run.
# Usage: summary.sh [tasks.json] [out.md]
set -uo pipefail

F="${1:-tasks.json}"
OUT="${2:-SUMMARY.md}"
PF="${PROGRESS_FILE:-PROGRESS.md}"
command -v jq >/dev/null || { echo "need jq"; exit 1; }
[ -f "$F" ] || { echo "no $F"; exit 1; }

branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "?")
base=$(git merge-base main HEAD 2>/dev/null || git rev-list --max-parents=0 HEAD 2>/dev/null | tail -1)

n_done=$(jq '[.stories[]|select(.status=="done")]|length' "$F")
n_def=$(jq '[.stories[]|select(.status=="deferred")]|length' "$F")
n_pend=$(jq '[.stories[]|select(.status=="pending")]|length' "$F")

{
  echo "# Nightshift summary — $(date '+%Y-%m-%d %H:%M')"
  echo "Branch: \`$branch\` · $n_done done · $n_def need-you · $n_pend pending"
  echo

  echo "## Done"
  if [ "$n_done" -gt 0 ]; then
    jq -r '.stories[]|select(.status=="done")|"- [\(.id)] \(.title) — commit \(.commit // "?")"' "$F"
  else echo "_none_"; fi
  echo

  echo "## Needs you / blocked"
  if [ "$n_def" -gt 0 ]; then
    jq -r '.stories[]|select(.status=="deferred")|"\(.id)\t\(.title)"' "$F" | while IFS=$'\t' read -r id t; do
      reason=$(grep -E "DEFER task $id " "$PF" 2>/dev/null | tail -1 | sed -E 's/.*\): *(.*) — after.*/\1/')
      echo "- [$id] $t — ${reason:-see journal}"
    done
    echo
    echo "→ See **QUESTIONS.md** for suggested actions."
  else echo "_none_"; fi
  echo

  echo "## Decisions / changes"
  echo "Per-task commits this branch (rationale in \`$PF\` and \`.nightshift/logs/\`):"
  if [ -n "$base" ]; then
    git log --oneline "$base"..HEAD 2>/dev/null | grep 'nightshift: task' | sed 's/^/- /' || echo "_none_"
  else echo "_none_"; fi
  echo

  echo "## Next up"
  if [ "$n_pend" -gt 0 ]; then
    jq -r '([.stories[]|select(.status=="done")|.id]) as $d
      | [.stories[]|select(.status=="pending")|select(((.deps//[])-$d)|length==0)]
      | sort_by(.priority)[] | "- [\(.id)] \(.title)"' "$F"
    echo "_(plus any blocked on the above)_"
  else echo "_queue empty_"; fi
  echo

  echo "## How to review"
  echo '```bash'
  echo "git switch $branch"
  echo "git log --oneline ${base:-HEAD}..HEAD"
  echo "git show <commit>"
  echo '```'
} > "$OUT"

# QUESTIONS.md — bundle everything needing a human, with a suggested action.
QOUT="QUESTIONS.md"
{
  echo "# Nightshift — needs you ($(date '+%Y-%m-%d %H:%M'))"
  echo
  if [ "$n_def" -gt 0 ]; then
    jq -r '.stories[]|select(.status=="deferred")|"\(.id)\t\(.title)\t\(.attempts // 0)"' "$F" \
      | while IFS=$'\t' read -r id t att; do
      reason=$(grep -E "DEFER task $id " "$PF" 2>/dev/null | tail -1 | sed -E 's/.*\): *(.*) — after.*/\1/')
      echo "## [$id] $t"
      echo "- Blocked because: ${reason:-see journal} (after ${att} attempt(s))"
      echo "- Suggested: split this into smaller (≤30-min) stories in tasks.json, OR fix the blocker"
      echo "  and set its status back to \"pending\" to re-queue it."
      echo
    done
  else
    echo "_Nothing needs you — no deferred tasks._"
  fi
} > "$QOUT"

echo "wrote $OUT and $QOUT ($n_done done, $n_def need-you, $n_pend pending)"
