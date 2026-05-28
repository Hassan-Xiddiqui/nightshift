# Nightshift — Phase 0 Runbook

Phase 0 proves the loop. It drives the OFFICIAL `claude` CLI, one task at a time,
committing each, until the queue is empty.

## Files
- `nightshift.sh`   the engine (loop)
- `CLAUDE.md`        standing rules Claude reads each task
- `tasks.json`       your task queue (edit this)
- `mock_claude.sh`   a fake "claude" for a dry run that costs nothing

## 1. Dry run (no quota used) — confirm the machinery
```
mkdir demo && cd demo && git init
cp ../nightshift.sh ../mock_claude.sh ../tasks.json ../CLAUDE.md .
git add -A && git commit -m init
CLAUDE_CMD="./mock_claude.sh" ./nightshift.sh
```
You should see each task picked in dependency order, committed, marked done.
Check: `git log --oneline` and the updated `tasks.json`.

## 2. Real run — on a throwaway branch of a real project
```
cd your-project
git switch -c nightshift-test
# copy nightshift.sh, CLAUDE.md, and a hand-written tasks.json here
TEST_CMD="npm test" ./nightshift.sh         # set TEST_CMD to your real tests
```
Requirements: `jq` and the `claude` CLI installed; you're logged in; a green
test baseline. Start with 2 small tasks. Read the diff afterward.

## Knobs (env vars)
- `CLAUDE_CMD`   default `claude` (set to `./mock_claude.sh` for dry runs)
- `TEST_CMD`     validation gate; empty = skip (Phase 0)
- `ALLOWED_TOOLS` default `Read,Edit,Bash(git:*)`
- `MAX_TASKS`    iteration safety cap (default 100)

## Phase 0 limitations (fixed in Phase 1)
- No 5-hour limit pause/resume yet — that's Phase 1.
- No retry/decompose — a failing task is simply deferred.
- Uses `git add -A` — Phase 1 scopes staging and adds secret deny rules.
- No circuit breaker yet.
