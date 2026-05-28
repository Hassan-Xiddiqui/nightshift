#!/usr/bin/env bash
# Nightshift — Phase 0 engine. Drives the OFFICIAL claude CLI in a loop.
set -euo pipefail

TASKS_FILE="${TASKS_FILE:-tasks.json}"
PROGRESS_FILE="${PROGRESS_FILE:-PROGRESS.md}"
CLAUDE_CMD="${CLAUDE_CMD:-claude}"        # override to mock in testing
TEST_CMD="${TEST_CMD:-}"                  # empty in Phase 0 = skip validation
ALLOWED_TOOLS="${ALLOWED_TOOLS:-Read,Edit,Bash(git:*)}"
MAX_TASKS="${MAX_TASKS:-100}"             # iteration safety cap

log() { printf '%s %s\n' "$(date '+%H:%M:%S')" "$*"; }

command -v jq >/dev/null || { echo "need jq"; exit 1; }
[ -f "$TASKS_FILE" ] || { echo "no $TASKS_FILE"; exit 1; }
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "not a git repo"; exit 1; }
log "Nightshift on branch '$(git rev-parse --abbrev-ref HEAD)'"
[ -f "$PROGRESS_FILE" ] || echo "# Progress log" > "$PROGRESS_FILE"

select_next() {
  jq -r '
    ([ .stories[] | select(.status=="done") | .id ]) as $done
    | [ .stories[]
        | select(.status=="pending")
        | select( ((.deps // []) - $done) | length == 0 ) ]
    | sort_by(.priority) | .[0].id // empty
  ' "$TASKS_FILE"
}

set_status() {  # id status [commit]
  local id="$1" status="$2" commit="${3:-}" tmp; tmp=$(mktemp)
  jq --arg id "$id" --arg st "$status" --arg c "$commit" '
    .stories |= map(if .id==$id then
        .status=$st | (if $c!="" then .commit=$c else . end)
      else . end)' "$TASKS_FILE" > "$tmp" && mv "$tmp" "$TASKS_FILE"
}

count=0
while :; do
  id=$(select_next)
  [ -z "$id" ] && { log "No pending tasks. Done."; break; }
  count=$((count+1)); [ "$count" -gt "$MAX_TASKS" ] && { log "MAX_TASKS cap"; break; }

  title=$(jq -r --arg id "$id" '.stories[]|select(.id==$id)|.title' "$TASKS_FILE")
  accept=$(jq -r --arg id "$id" '.stories[]|select(.id==$id)|.acceptance[]?' "$TASKS_FILE" | sed 's/^/- /')
  autonomy=$(jq -r '.autonomy // "balanced"' "$TASKS_FILE")
  log "▶ Task $id: $title"
  set_status "$id" "in_progress"

  prompt="Work autonomously on ONE task. Follow CLAUDE.md.
Autonomy tier: $autonomy
Task: $title
Acceptance criteria:
$accept
Recent progress:
$(tail -n 20 "$PROGRESS_FILE")
Implement ONLY this task and meet the acceptance criteria."

  if "$CLAUDE_CMD" -p "$prompt" --permission-mode acceptEdits --allowedTools "$ALLOWED_TOOLS"; then rc=0; else rc=$?; fi
  if [ "$rc" -ne 0 ]; then
    log "✗ Task $id: claude exit $rc → deferred (Phase 0: no retry yet)"
    set_status "$id" "deferred"
    { echo; echo "## $(date '+%H:%M:%S') — Task $id: $title"; echo "Status: DEFERRED (exit $rc)"; } >> "$PROGRESS_FILE"
    continue
  fi

  if [ -n "$TEST_CMD" ] && ! eval "$TEST_CMD"; then
    log "✗ Task $id: tests failed → deferred"
    set_status "$id" "deferred"
    { echo; echo "## $(date '+%H:%M:%S') — Task $id: $title"; echo "Status: DEFERRED (tests failed)"; } >> "$PROGRESS_FILE"
    continue
  fi

  git add -A   # Phase 0 simplification — Phase 1 scopes this + adds secret deny rules
  git commit -q --allow-empty -m "nightshift: task $id — $title"
  sha=$(git rev-parse --short HEAD)
  set_status "$id" "done" "$sha"
  { echo; echo "## $(date '+%H:%M:%S') — Task $id: $title"; echo "Status: done (commit $sha)"; } >> "$PROGRESS_FILE"
  git add "$TASKS_FILE" "$PROGRESS_FILE"; git commit -q -m "nightshift: state after task $id" || true
  log "✓ Task $id done ($sha)"
done

done_n=$(jq '[.stories[]|select(.status=="done")]|length' "$TASKS_FILE")
def_n=$(jq '[.stories[]|select(.status=="deferred")]|length' "$TASKS_FILE")
log "Finished. $done_n done, $def_n deferred."
