#!/usr/bin/env bash
# Nightshift — Phase 1 engine. Drives the OFFICIAL claude CLI in a loop, safely.
set -uo pipefail

# Load settings from a config file (one place instead of env vars on every run).
# If present, values here take precedence; otherwise the env/defaults below apply.
# Point NIGHTSHIFT_CONFIG elsewhere, or just don't create the file, to use env vars.
NIGHTSHIFT_CONFIG="${NIGHTSHIFT_CONFIG:-.nightshift/config}"
[ -f "$NIGHTSHIFT_CONFIG" ] && . "$NIGHTSHIFT_CONFIG"

# Directory this script lives in (so we can find sibling scripts wherever installed).
SELF_DIR="$(cd "$(dirname "$0")" 2>/dev/null && pwd || echo .)"

TASKS_FILE="${TASKS_FILE:-tasks.json}"
PROGRESS_FILE="${PROGRESS_FILE:-PROGRESS.md}"
CLAUDE_CMD="${CLAUDE_CMD:-claude}"        # override to mock in testing
TEST_CMD="${TEST_CMD:-}"                  # empty = skip validation gate
ALLOWED_TOOLS="${ALLOWED_TOOLS:-Read,Edit,Bash(git:*)}"
MAX_TASKS="${MAX_TASKS:-100}"             # iteration safety cap

# --- Phase 1 safety knobs ---
CIRCUIT_MAX="${CIRCUIT_MAX:-3}"           # halt after N consecutive failures
TASK_TIMEOUT="${TASK_TIMEOUT:-30m}"       # per-task wall clock (timeout(1) format)
MAX_ATTEMPTS="${MAX_ATTEMPTS:-2}"         # 1 retry then defer
RESET_WAIT="${RESET_WAIT:-18000}"         # fallback seconds to wait on usage limit (5h)
SECRET_DENY="${SECRET_DENY:-.env secrets/ .pem .key id_rsa credentials .p12}"
LEARNINGS_FILE="${LEARNINGS_FILE:-LEARNINGS.md}"   # fed into every task prompt
# Output patterns that mean the SUBSCRIPTION usage limit was hit (5-hour or weekly),
# so the loop should wait for reset and resume — NOT a transient 429 (those fall
# through to the normal retry ladder). Strings grounded in the claude 2.1.x binary:
# "usage limit reached", "5-hour session limit", "resets in", "out of usage credits",
# "weekly limit", "7-day", "upgrade to increase your usage limit".
LIMIT_PATTERN="${LIMIT_PATTERN:-(usage limit reached|out of (extra )?usage|out of usage credits|5-?hour( session)? limit|7-?day (weekly )?limit|weekly limit|limit will reset|resets in|upgrade to increase your usage limit)}"

RUN_LOG="${RUN_LOG:-}"   # set after the repo check; tailable event log
log() {
  printf '%s %s\n' "$(date '+%H:%M:%S')" "$*"
  [ -n "$RUN_LOG" ] && printf '%s %s\n' "$(date '+%H:%M:%S')" "$*" >> "$RUN_LOG"
}
notify() {  # log-only notifications (Phase 1 choice); journaled + run log
  printf '%s [notify] %s\n' "$(date '+%H:%M:%S')" "$*"
  [ -n "$RUN_LOG" ] && printf '%s [notify] %s\n' "$(date '+%H:%M:%S')" "$*" >> "$RUN_LOG"
  { echo; echo "## $(date '+%H:%M:%S') — $*"; } >> "$PROGRESS_FILE"
}

command -v jq >/dev/null || { echo "need jq"; exit 1; }
[ -f "$TASKS_FILE" ] || { echo "no $TASKS_FILE"; exit 1; }
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "not a git repo"; exit 1; }

# (Phase 3) Observability: per-run event log under .nightshift/logs/ (gitignored).
mkdir -p .nightshift/logs 2>/dev/null || true
RUN_LOG="${RUN_LOG:-.nightshift/logs/run-$(date +%Y%m%d-%H%M%S).log}"

# (1f) Branch isolation — never run on main/master.
branch="$(git rev-parse --abbrev-ref HEAD)"
case "$branch" in
  main|master) echo "REFUSE: on '$branch'. Switch to a throwaway branch first."; exit 1;;
esac
log "Nightshift on branch '$branch'"
[ -f "$PROGRESS_FILE" ] || echo "# Progress log" > "$PROGRESS_FILE"

command -v timeout >/dev/null || log "WARN: 'timeout' not found — per-task timeout disabled"

# Commit the bookkeeping files (task queue + journal). Called after every state
# change so the tree is always clean before we discard the agent's work files.
commit_state() {  # msg
  git add -- "$TASKS_FILE" "$PROGRESS_FILE" "$LEARNINGS_FILE" 2>/dev/null || true
  git diff --cached --quiet 2>/dev/null || git commit -q -m "nightshift: $1" || true
}

# Discard the agent's uncommitted WORK (tracked edits + untracked files), but NEVER
# the bookkeeping files (committed by commit_state) or gitignored files (e.g. .env).
# This keeps the "each task starts from a clean tree" invariant.
clean_tree() {
  git reset -q --hard
  git clean -fdq -e "$TASKS_FILE" -e "$PROGRESS_FILE" -e "$LEARNINGS_FILE" \
    -e .nightshift/logs -e STATUS.md -e SUMMARY.md -e QUESTIONS.md
}

# True if the working tree has agent changes, ignoring bookkeeping + our own
# ephemeral outputs (works even if the user hasn't gitignored them).
tree_dirty() {
  [ -n "$(git status --porcelain -- . ":!$TASKS_FILE" ":!$PROGRESS_FILE" ":!$LEARNINGS_FILE" \
      ":!.nightshift/logs" ":!STATUS.md" ":!SUMMARY.md" ":!QUESTIONS.md")" ]
}

# (Phase 3) Live status snapshot, rewritten each task. Tail PROGRESS.md for the stream.
write_status() {  # current-activity
  {
    echo "# Nightshift status — $(date '+%Y-%m-%d %H:%M:%S')"
    echo "Branch: $branch"
    echo "Now: ${1:-idle}"
    jq -r '"Queue: \([.stories[]|select(.status=="done")]|length) done, "
      + "\([.stories[]|select(.status=="deferred")]|length) deferred, "
      + "\([.stories[]|select(.status=="pending")]|length) pending, "
      + "\([.stories[]|select(.status=="in_progress")]|length) running"' "$TASKS_FILE"
    echo "Log: ${RUN_LOG:-n/a}"
  } > STATUS.md 2>/dev/null || true
}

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

bump_attempt() {  # id  -> increments attempts, echoes new count
  local id="$1" tmp; tmp=$(mktemp)
  jq --arg id "$id" '.stories |= map(if .id==$id then .attempts=((.attempts//0)+1) else . end)' \
    "$TASKS_FILE" > "$tmp" && mv "$tmp" "$TASKS_FILE"
  jq -r --arg id "$id" '.stories[]|select(.id==$id)|.attempts//0' "$TASKS_FILE"
}

# Files changed in the working tree that match the secret deny list.
secret_hits() {
  local changed; changed=$(git status --porcelain | sed 's/^...//')
  local f pat
  printf '%s\n' "$changed" | while IFS= read -r f; do
    [ -z "$f" ] && continue
    for pat in $SECRET_DENY; do
      case "$f" in *"$pat"*) echo "$f"; break;; esac
    done
  done
}

consec=0   # consecutive failures (circuit breaker)

# Record a failure: bump attempts, retry or defer, persist state, then discard the
# failed task's work so the next task starts clean. Trips the breaker if needed.
fail_task() {  # id title reason
  local id="$1" title="$2" reason="$3" att
  att=$(bump_attempt "$id")
  consec=$((consec+1))
  if [ "$att" -lt "$MAX_ATTEMPTS" ]; then
    log "✗ Task $id: $reason → retry ($att/$MAX_ATTEMPTS)"
    set_status "$id" "pending"
    notify "RETRY task $id ($title): $reason — attempt $att/$MAX_ATTEMPTS"
  else
    log "✗ Task $id: $reason → deferred (attempts exhausted)"
    set_status "$id" "deferred"
    notify "DEFER task $id ($title): $reason — after $att attempts"
  fi
  commit_state "after failed task $id"
  clean_tree
  if [ "$consec" -ge "$CIRCUIT_MAX" ]; then
    notify "CIRCUIT BREAKER: $consec consecutive failures — halting"
    exit 2
  fi
}

# Full autonomy-tier rules embedded in each prompt (not just the label).
autonomy_rules() {  # tier
  case "$1" in
    strict) echo "Implement only. No new dependencies. No approach or scope changes. If unclear, STOP and say you are blocked rather than guessing.";;
    autonomous) echo "You may choose the approach and adjust scope toward the goal. State every non-trivial decision and why.";;
    *) echo "You may pick libraries and structure within the existing stack and make reversible calls. State what you chose and why. Defer approach/scope changes.";;
  esac
}

# LEARNINGS.md is durable knowledge fed into every prompt to cut repeat mistakes.
[ -f "$LEARNINGS_FILE" ] || printf '# Learnings\n\n_Append durable lessons here; they are fed into every task prompt._\n' > "$LEARNINGS_FILE"

# Ensure bookkeeping is tracked & clean before the loop starts.
commit_state "initial state"

# Require a clean baseline so clean_tree only ever discards a task's OWN work,
# never the user's pre-existing uncommitted changes.
if tree_dirty; then
  echo "REFUSE: working tree has uncommitted changes (besides $TASKS_FILE/$PROGRESS_FILE)."
  echo "        Commit or stash them first so Nightshift starts from a clean baseline."
  exit 1
fi

count=0
while :; do
  id=$(select_next)
  [ -z "$id" ] && { log "No pending tasks. Done."; break; }
  count=$((count+1)); [ "$count" -gt "$MAX_TASKS" ] && { log "MAX_TASKS cap"; break; }

  # Clean-tree invariant: discard any leftover agent work from a prior task.
  if tree_dirty; then log "  tree not clean — discarding leftover work"; clean_tree; fi

  title=$(jq -r --arg id "$id" '.stories[]|select(.id==$id)|.title' "$TASKS_FILE")
  accept=$(jq -r --arg id "$id" '.stories[]|select(.id==$id)|.acceptance[]?' "$TASKS_FILE" | sed 's/^/- /')
  autonomy=$(jq -r '.autonomy // "balanced"' "$TASKS_FILE")
  log "▶ Task $id: $title"
  set_status "$id" "in_progress"
  write_status "Task $id: $title"

  prompt="Work autonomously on ONE task. Follow the operating rules in .nightshift/RULES.md (and this project's CLAUDE.md if present).
Autonomy tier: $autonomy — $(autonomy_rules "$autonomy")
Task: $title
Acceptance criteria:
$accept
Learnings so far (avoid repeating these):
$(tail -n 40 "$LEARNINGS_FILE" 2>/dev/null)
Recent progress:
$(tail -n 20 "$PROGRESS_FILE")
Implement ONLY this task and meet the acceptance criteria."

  # (1a) Run with per-task timeout, capturing output so we can detect the usage limit.
  logf=$(mktemp)
  if command -v timeout >/dev/null; then
    timeout "$TASK_TIMEOUT" "$CLAUDE_CMD" -p "$prompt" --permission-mode acceptEdits --allowedTools "$ALLOWED_TOOLS" 2>&1 | tee "$logf"
    rc=${PIPESTATUS[0]}
  else
    "$CLAUDE_CMD" -p "$prompt" --permission-mode acceptEdits --allowedTools "$ALLOWED_TOOLS" 2>&1 | tee "$logf"
    rc=${PIPESTATUS[0]}
  fi

  # (1a) Usage limit? Wait for reset and resume the SAME task — not a failure.
  if grep -qiE "$LIMIT_PATTERN" "$logf"; then
    rm -f "$logf"
    notify "PAUSE: usage limit hit on task $id — waiting ${RESET_WAIT}s then resuming"
    set_status "$id" "pending"; commit_state "pause on task $id"
    clean_tree
    sleep "$RESET_WAIT"
    notify "RESUME: retrying task $id after limit wait"
    continue
  fi
  rm -f "$logf"

  # Nonzero exit (incl. 124 = timeout) → failure ladder.
  if [ "$rc" -ne 0 ]; then
    reason=$([ "$rc" -eq 124 ] && echo "timeout after $TASK_TIMEOUT" || echo "claude exit $rc")
    fail_task "$id" "$title" "$reason"
    continue
  fi

  # (1d) Validation gate — tests must pass before commit.
  if [ -n "$TEST_CMD" ] && ! eval "$TEST_CMD"; then
    fail_task "$id" "$title" "tests failed"
    continue
  fi

  # (1c) Secret deny — if the task touched secret paths, do NOT commit; defer.
  hits=$(secret_hits)
  if [ -n "$hits" ]; then
    notify "BLOCKED task $id ($title): touched secret-denied paths: $(echo $hits | tr '\n' ' ')— not committing"
    fail_task "$id" "$title" "touched secret-denied paths"
    continue
  fi

  # Stage the task's WORK only — exclude bookkeeping + our ephemera so the no-op
  # guard measures real output (works even if these aren't gitignored).
  git add -A -- . ":!$TASKS_FILE" ":!$PROGRESS_FILE" ":!$LEARNINGS_FILE" \
    ":!STATUS.md" ":!SUMMARY.md" ":!QUESTIONS.md" ":!.nightshift/logs"

  # (1d) No-op guard — never commit an empty change (fixes the --allow-empty false-success bug).
  if git diff --cached --quiet; then
    fail_task "$id" "$title" "no changes produced"
    continue
  fi

  git commit -q -m "nightshift: task $id — $title"
  sha=$(git rev-parse --short HEAD)
  set_status "$id" "done" "$sha"
  consec=0
  { echo; echo "## $(date '+%H:%M:%S') — Task $id: $title"; echo "Status: done (commit $sha)"; } >> "$PROGRESS_FILE"
  commit_state "state after task $id"
  log "✓ Task $id done ($sha)"
done

done_n=$(jq '[.stories[]|select(.status=="done")]|length' "$TASKS_FILE")
def_n=$(jq '[.stories[]|select(.status=="deferred")]|length' "$TASKS_FILE")
log "Finished. $done_n done, $def_n deferred."

# (Phase 3) Morning handoff + idle status.
write_status "idle (run finished)"
if [ -x "$SELF_DIR/summary.sh" ]; then
  PROGRESS_FILE="$PROGRESS_FILE" "$SELF_DIR/summary.sh" "$TASKS_FILE" SUMMARY.md >/dev/null 2>&1 \
    && log "Wrote SUMMARY.md and STATUS.md." || true
fi
