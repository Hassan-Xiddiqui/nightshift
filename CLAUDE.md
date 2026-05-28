# CLAUDE.md — Nightshift (single-file edition, full plan A–Z)

> **What this file is.** The complete package for "Nightshift" — an automated
> loop that drives the official `claude` CLI to do software tasks one at a time,
> commit each, and keep going. It contains: the operating rules (Part 1), setup
> (Part 2), the FULL A–Z roadmap with checkpoint questions and the collaboration
> protocol (Part 3), and the runnable source files (Appendix).
>
> **To install:** put this file at your project's root, open Claude Code in the
> project, and say: *"Read CLAUDE.md and set up Nightshift as described in Part 2,
> then walk me through the roadmap in Part 3."*
>
> ────────────────────────────────────────────────────────────────────────
> **TWO MODES — read this.**
> • **RUNNING A TASK in the loop:** obey ONLY Part 1. Parts 2–3 and the Appendix
>   are NOT task work. Never pause to ask the user mid-run — defer via QUESTIONS.
> • **BUILDING Nightshift WITH the user (interactive):** follow Part 3's
>   collaboration protocol — check in and ask the checkpoint questions before
>   each phase.
> ────────────────────────────────────────────────────────────────────────

---

# PART 1 — OPERATING RULES  (followed on every task in the loop)

You are doing ONE task at a time inside an automated loop. These rules always apply.

## Irreversibility gate (never do these without human approval)
Never delete data/files outside the working tree, call production or external
APIs with side effects, force-push, rewrite git history, or read/print secrets
(`.env*`, `secrets/**`, tokens, keys). If a task seems to require any of these,
STOP that task and say so plainly so the loop defers it.

## Work safely
- Stay on the current branch; never touch `main`/`master`.
- Implement ONLY the task you were given; meet its acceptance criteria.
- Do not add unrelated changes. Keep the change small and reviewable.

## Autonomy tier (passed to you in each task prompt)
- **strict** — implement only; no new dependencies, no approach/scope changes; if
  unclear, say you're blocked rather than guessing.
- **balanced** (default) — may pick libraries/structure within the existing stack
  and make reversible calls; state what you chose and why; defer approach/scope.
- **autonomous** — may choose the approach and adjust scope toward the goal; state
  every non-trivial decision and why.

## When blocked
Say so plainly and explain why. The loop defers the task and moves on. Never loop
forever retrying the same failing thing.

## Project context (FILL IN during setup)
- **Stack:** Bash shell tooling (`.nightshift/nightshift.sh` engine) + jq, driving the official `claude` CLI. No app runtime.
- **Test command:** none yet — dry run uses `.nightshift/mock_claude.sh`; no app under test.
- **Conventions / do-not-touch:** keep `*.sh` LF (`.gitattributes`); never touch `main`/`master`; always run on a throwaway branch; official `claude` CLI only (ban-safety); never stage/print secrets.

---

# PART 2 — SETUP & USAGE  (one-time)

## Target folder structure
```
your-project/                 your existing git repo (run claude from here)
├── CLAUDE.md                 THIS file — at the root (claude auto-loads it)
├── PROGRESS.md               created automatically on first run
├── .nightshift/              tooling tucks in here
│   ├── nightshift.sh         the engine
│   ├── mock_claude.sh        free dry-run fake
│   └── tasks.json            the task queue (edit this)
└── ...your code...
```

## Prerequisites
`git`, `jq`, and the official `claude` CLI installed and logged in. For real runs,
a test command that currently passes.

## Setup steps (what Claude Code should do)
1. Confirm git repo; confirm `jq` and `claude` installed. If not, report what to
   install and stop.
2. Create `.nightshift/` and write `nightshift.sh`, `mock_claude.sh`, `tasks.json`
   from the Appendix. Keep THIS file at the root.
3. `chmod +x .nightshift/nightshift.sh .nightshift/mock_claude.sh`.
4. Detect the stack and test command; fill in Part 1's "Project context". Show the
   diff and ask the user to confirm before saving.
5. Confirm clean tree and that tests pass. If tests fail, stop and report.
6. DRY RUN (no quota): branch `nightshift-test`, then
   `TASKS_FILE=.nightshift/tasks.json CLAUDE_CMD=".nightshift/mock_claude.sh" .nightshift/nightshift.sh`
   Report tasks run, commits, final statuses.
7. Report health + the exact REAL supervised run command. Do NOT run a real
   autonomous job during setup; never use `--dangerously-skip-permissions`; never
   touch secrets.

## How to run (after setup), always on a throwaway branch
- **Free dry run:** `TASKS_FILE=.nightshift/tasks.json CLAUDE_CMD=".nightshift/mock_claude.sh" .nightshift/nightshift.sh`
- **Real supervised run:** `TASKS_FILE=.nightshift/tasks.json TEST_CMD="<your tests>" .nightshift/nightshift.sh`

Knobs: `CLAUDE_CMD` (default `claude`), `TEST_CMD` (empty skips the gate),
`ALLOWED_TOOLS` (default `Read,Edit,Bash(git:*)`), `MAX_TASKS` (default 100).

## Task queue format (`.nightshift/tasks.json`)
Each story: `id`, `title`, `priority` (lower runs first), `deps` (ids that must
finish first), `acceptance` (checks), `status` ("pending"), `attempts` (0),
`commit` (null). Top-level `autonomy`: strict / balanced / autonomous.

---

# PART 3 — THE FULL ROADMAP (A–Z) + HOW WE BUILD IT TOGETHER

## Vision
Nightshift is an "AI dev partner that works in shifts." You hand it a scoped
software task and an autonomy level; it works task-by-task via the official
Claude Code CLI, decides within its tier, commits and journals as it goes, waits
out the 5-hour limit and resumes, and leaves a morning summary to review and
steer. It can build any software (web, mobile, backend, agents).

## Architecture in one line
An **orchestration workflow** (the fixed outer loop: select → run → validate →
commit → repeat) that runs an **agent** (Claude Code) inside each task. Memory
lives outside the model in files + git. Governance = Part 1 rules + autonomy tier
+ irreversibility gate.

## Ground rules / constraints (settled — do not relitigate)
- Plan: **Claude Max 5x**. Daytime and overnight share one quota pool.
- Use the full night; handle the 5-hour limit by **waiting for the reset and
  resuming** — NOT stopping at 90%, NOT rotating accounts.
- **Ban-safety (critical):** always drive the OFFICIAL `claude` CLI. Never spoof
  the Claude Code client, never use subscription OAuth in a custom client, never
  rotate/share accounts, don't run 24/7. If usage outgrows the subscription, move
  the loop to an **API key** (pay-per-token).
- Always run on a throwaway branch. SUPERVISED ONLY until Phase 1 is done.

## COLLABORATION PROTOCOL — how Claude Code must work with the user while building
> Applies to interactive build sessions, NOT to autonomous loop runs.
1. We build **phase by phase, in order.** Phase 0 is already DONE.
2. **Before starting a phase:** restate its goal in 1–2 plain sentences, ask that
   phase's **Checkpoint Questions**, and WAIT for answers. Do not write code for
   the phase until the user has answered.
3. **During a phase:** keep changes small; show diffs; explain choices simply.
4. **After a phase:** demonstrate it against the "Done when" criteria, then ask the
   user to confirm before moving to the next phase.
5. If the user seems unsure, slow down, explain in plain language, and offer a
   recommendation — never leave them stuck. One question at a time is fine.
6. Track progress by updating the "STATUS" line on each phase below.

---

## PHASE 0 — Skeleton engine   ·   STATUS: ✅ DONE (built & tested)
**Built:** the loop (select task → run claude → commit → mark done), dependency
ordering, defer-on-failure, the PROGRESS journal, and a mock for free dry runs.
**Done when:** runs a multi-task queue in dependency order, commits each, defers a
failing task, and blocks its dependents. (Verified.)
**Checkpoint questions (confirm before Phase 1):**
- Did the dry run work on your machine?
- Did a supervised real run on a throwaway branch behave well?
- Any rule in Part 1 you want changed before we harden it?

## PHASE 1 — Unattended safety   ·   STATUS: ✅ DONE (merged to main)   ·   TOP PRIORITY
> Settled this phase: circuit breaker = 3 consecutive failures · per-task timeout = 30m ·
> wait-for-reset on the 5h limit (RESET_WAIT fallback) · secret deny = `.env* secrets/ *.pem *.key id_rsa* credentials* *.p12` ·
> notifications = log-only. Engine refuses a dirty baseline and on `main`/`master`; `clean_tree`
> keeps each task starting clean. 5h-limit detection (`LIMIT_PATTERN`) hardened against the actual
> claude 2.1.x binary strings ("usage limit reached", "5-hour session limit", "resets in",
> "out of usage credits", "weekly limit", "upgrade to increase your usage limit") and pattern-tested:
> matches real limit messages, ignores transient 429s; end-to-end pause/resume verified with real-style
> wording. REMAINING CAVEAT: `RESET_WAIT` is a fixed 5h fallback, not a parsed reset time, and the live
> 5h event itself can only be confirmed by actually hitting quota.
**Build:** (a) 5-hour limit handling — detect via timeout + output parse + exit
code, parse the reset time, wait, then resume the SAME task (not counted as a
failure); (b) circuit breaker — halt after N consecutive failures; (c) scoped git
staging + secret deny rules (replace `git add -A`); (d) enforced validation gate
(tests must pass before commit); (e) failure ladder: retry → auto-decompose →
defer; (f) branch/worktree isolation check.
**Done when:** survives a forced limit pause and resumes; halts cleanly after N
failures; never stages secrets; a failing task retries then defers.
**Checkpoint questions:**
- Circuit-breaker threshold (e.g., 3 consecutive failures)?
- Per-task timeout (e.g., 20–30 min)?
- Confirm: wait-for-reset (not stop-at-90%, not account rotation)?
- Which paths are secret/off-limits and must never be staged?
- Want a notification (desktop/Slack) on pause, resume, and finish?

## PHASE 2 — Planning front end (lite, pre-BMAD)   ·   STATUS: ✅ DONE (merged to main)
> Settled: story granularity = one commit / ≤30 min · premortem step = yes · DESIGN.md first
> (gate 1) then tasks.json (gate 2) · planner lives in the `nightshift-plan` skill ·
> `.nightshift/validate_tasks.sh` checks schema, unique ids, dep refs, and dependency cycles.
**Build:** an interactive step that turns "build X" into a short design note and a
populated `tasks.json` of right-sized stories with acceptance criteria; optional
premortem pass. (This is the seam BMAD augments in Phase 5.)
**Done when:** "build X" yields a sensible, dependency-ordered `tasks.json` you
approve.
**Checkpoint questions:**
- How granular should a story be (rough effort each)?
- Want a premortem (edge-case stress test) step?
- Save the design note as a file for your review first?
- Use this lite planner now, or skip straight to BMAD in Phase 5?

## PHASE 3 — Observability + morning handoff   ·   STATUS: ✅ DONE (merged to main)
> Settled: minimal view (no web dashboard) · `STATUS.md` (live, rewritten each task) +
> tailable `.nightshift/logs/run-*.log` · `SUMMARY.md` sections = Done+commits / Needs-you-blocked /
> Decisions-changes / Next-up + how-to-review, via `.nightshift/summary.sh` (also run on demand,
> e.g. "I'm awake"). Logs + STATUS.md + SUMMARY.md are gitignored ephemera (engine ignores them too).
**Build:** a `SUMMARY.md` generator (Done / Decisions / Needs-you / Next /
how-to-review), triggered at run end or when you say "I'm awake"; plus a minimal
live status view (tail log + `STATUS.md`). Full web dashboard deferred.
**Done when:** after a run you get a clear `SUMMARY.md` and can watch progress live.
**Checkpoint questions:**
- Minimal status view first, or invest in a web dashboard now?
- What matters most in the morning summary?
- Where should logs live?

## PHASE 4 — Polish   ·   STATUS: ✅ DONE (merged to main)
> Settled: default tier = balanced · full tier rules embedded in each prompt (not just the label) ·
> `LEARNINGS.md` (tracked, durable) fed into every prompt · blockers bundled into `QUESTIONS.md`
> (gitignored) and echoed in SUMMARY · auto-decompose = LITE (defer + QUESTIONS entry suggesting a split).
**Build:** autonomy tiers fully wired into prompts; `QUESTIONS.md` bundling of
human-needed items; `LEARNINGS.md` fed into future prompts; auto-decompose of
repeatedly-failing tasks.
**Done when:** a blocked task decomposes or defers gracefully; learnings cut repeat
mistakes.
**Checkpoint questions:**
- Default autonomy tier for your projects?
- How should deferred questions reach you in the morning?

## PHASE 5 — BMAD integration   ·   STATUS: ⬜   ·   AFTER Nightshift is complete
**Goal:** use BMAD's mature PRD → architecture → stories pipeline for PLANNING,
then feed its stories into Nightshift for autonomous EXECUTION. Planning = BMAD;
execution = Nightshift.
**Build:** (a) install BMAD (full installer OR the Claude-Code-native skills
variant) in the project; (b) run BMAD interactively to produce stories; (c) a
small adapter mapping BMAD's story output into our `tasks.json` schema
(id/priority/deps/acceptance); (d) verify the seam on one real feature.
**Done when:** a BMAD-planned feature runs end-to-end through Nightshift overnight.
**Checkpoint questions:**
- Full BMAD installer or the Claude-Code-native skills version?
- Which BMAD agents/workflows (PM / architect / scrum-master / dev / QA)?
- How much of BMAD's QA-gate should become Nightshift validation gates?
- Confirm BMAD's actual story output format before we build the adapter.

---

## DECISIONS LOG (settled)
Max 5x · build-our-own (not adopt a repo) · drive official CLI (ban-safe) ·
full-night with wait-for-reset (no 90% stop, no account rotation) · Bash core
engine · BMAD is a post-Nightshift planning layer (Phase 5).

## OPEN DECISIONS (parking lot — resolve at the relevant phase)
Dashboard scope (minimal vs web) · circuit-breaker threshold · per-task timeout ·
notifications · story granularity · BMAD variant.

---

# APPENDIX — source files to create in `.nightshift/`

### `.nightshift/nightshift.sh`
```bash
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
```

### `.nightshift/mock_claude.sh`
```bash
#!/usr/bin/env bash
# Mock of `claude -p` for testing the loop WITHOUT real Claude Code.
# It "does the task" by writing a file, so there's a real git diff.
prompt=""
while [ $# -gt 0 ]; do case "$1" in -p) prompt="$2"; shift 2;; *) shift;; esac; done
title=$(printf '%s\n' "$prompt" | grep -m1 '^Task: ' | sed 's/^Task: //')
slug=$(printf '%s' "$title" | tr '[:upper:] ' '[:lower:]_' | tr -cd 'a-z0-9_')
mkdir -p src && echo "// implemented: $title" >> "src/${slug:-task}.txt"
echo "[mock-claude] implemented: $title"
```

### `.nightshift/tasks.json`
```json
{
  "feature": "demo",
  "autonomy": "balanced",
  "stop_condition": "all tasks done",
  "stories": [
    {"id":"1","title":"Create greeting module","priority":1,"deps":[],"acceptance":["greet returns hello"],"status":"pending","attempts":0,"commit":null},
    {"id":"2","title":"Add farewell module","priority":2,"deps":["1"],"acceptance":["bye returns goodbye"],"status":"pending","attempts":0,"commit":null},
    {"id":"3","title":"Wire modules into index","priority":3,"deps":["1","2"],"acceptance":["index imports both"],"status":"pending","attempts":0,"commit":null}
  ]
}
```