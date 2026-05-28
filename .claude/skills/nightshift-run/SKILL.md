---
name: nightshift-run
description: Use when launching, operating, or troubleshooting a Nightshift loop run — choosing between a free dry run and a supervised real run, setting the env-var knobs, enforcing the throwaway-branch and irreversibility guardrails, and reading the results afterward. Triggers on "run Nightshift", "start the loop", "dry run", "kick off a supervised run", or questions about TASKS_FILE / CLAUDE_CMD / TEST_CMD / ALLOWED_TOOLS / MAX_TASKS.
---

# Nightshift — Run the loop

Operate the Phase 0 engine safely. Runs under git-bash on Windows (or WSL), inside a git repo, always on a throwaway branch.

## Pre-flight (every run)
1. `git rev-parse --abbrev-ref HEAD` — confirm NOT on `main`/`master`. If it is, switch to a throwaway branch first (`git switch -c nightshift-<feature>`).
2. Clean working tree (`git status --porcelain` empty) or knowingly continuing prior work.
3. `.nightshift/tasks.json` exists and lists the intended stories with `status: "pending"`.
4. For real runs: a test command that currently passes.

## Two run modes

**Free dry run** (no quota, uses the mock — confirms the machinery):
```bash
TASKS_FILE=.nightshift/tasks.json CLAUDE_CMD=".nightshift/mock_claude.sh" .nightshift/nightshift.sh
```

**Supervised real run** (drives the real `claude` CLI):
```bash
TASKS_FILE=.nightshift/tasks.json TEST_CMD="<your test command>" .nightshift/nightshift.sh
```

## Knobs (env vars)
- `CLAUDE_CMD` — default `claude`; set to `.nightshift/mock_claude.sh` for dry runs.
- `TEST_CMD` — validation gate before each commit; empty skips the gate.
- `ALLOWED_TOOLS` — default `Read,Edit,Bash(git:*)`.
- `MAX_TASKS` — iteration safety cap (default 100).
- `TASKS_FILE`, `PROGRESS_FILE` — paths.

## Irreversibility gate (never without explicit human approval)
Never delete data outside the working tree, call production/external APIs with side effects, force-push, rewrite history, or read/print secrets. If a task needs any of these, it must STOP and defer.

## Phase 0 limitations to keep in mind while supervising
- **No 5-hour-limit pause/resume** — a hit limit fails the task; resume manually.
- **No retry/decompose** — a failing task is deferred, dependents blocked.
- **`git add -A`** stages everything (incl. secrets) — watch the diffs; do not run unattended near secret files.
- **No circuit breaker / no per-task timeout.**
- **Known bug:** engine commits with `--allow-empty`, so a task where Claude did nothing still marks `done` (false success). Verify each commit has a real diff: `git show --stat <sha>`.

These are fixed in Phase 1 — until then, **supervised only**.

## After a run, report
- Tasks done vs deferred (`jq '[.stories[]|.status] ' .nightshift/tasks.json`).
- Commits created (`git log --oneline`) and that each has a real diff.
- Any deferred task + reason (tail `PROGRESS.md`).
- Recommend next action (review diffs, re-queue deferred, or stop).
