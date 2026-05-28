---
name: nightshift
description: Use as the single entry point to run a Nightshift shift on a project — installs the engine if missing, detects the test command, creates a throwaway branch, plans the goal into an approved task list (one approval), then runs the loop unattended (plan-aware execute → test → commit per task, waits out the 5h limit) and leaves a SUMMARY. Triggers on "/nightshift", "start a nightshift", "run nightshift on this project", "kick off the night shift", or handing over an overnight goal.
---

# /nightshift — one-invoke orchestrator

The single command to hand a project to Nightshift. One human approval after planning,
then unattended for hours. Local-first (git-bash on Windows / WSL); not yet public.

## Flow (run top to bottom; stop only at the approval gate)

### 1. Preconditions
- Confirm git-bash/WSL + `git`, `jq`, official `claude` CLI installed (see nightshift-setup).
- Confirm we're in a **git repo** with a **clean tree**. If dirty, stop and ask to commit/stash.

### 2. Install the engine if missing
If `.nightshift/nightshift.sh` is absent in the current project, install it from the
plugin's bundled copy:
```bash
"${CLAUDE_PLUGIN_ROOT}/.nightshift/install.sh" "$PWD"
```
This seeds the project's `.nightshift/` (engine, `config`, `RULES.md`, starter `tasks.json`)
and wires `.gitignore`. It never overwrites an existing `config` or `tasks.json`.
(When running from a plain git clone instead of an installed plugin, use the repo's own
`.nightshift/install.sh` path.)

### 3. Configure (once)
Open `.nightshift/config`. Ensure `TEST_CMD` is set to the project's real test command
(detect it: package.json scripts, pytest, go test, etc.) and `ALLOWED_TOOLS` includes
`Write` so tasks can create files. Confirm `AUTONOMY` (default balanced).

### 4. Throwaway branch
Create/switch to a dedicated branch — never `main`/`master`:
```bash
git switch -c nightshift/$(date +%Y%m%d-%H%M)
```

### 5. Plan → APPROVE (the one gate)
First **gather project context**: read every Markdown doc in the project (`README*`,
`CLAUDE.md`, `docs/**`, any `**/*.md`), plus any doc the user explicitly points to
("plan from docs/spec.md"). Then use the **nightshift-plan** skill to turn the goal +
that context into `.nightshift/tasks.json`: DESIGN.md → premortem → ≤30-min stories → validate. Then:
```bash
.nightshift/validate_tasks.sh .nightshift/tasks.json
```
**Show the plan and WAIT for the user's approval.** This is the only stop. After this the
run is unattended — so the plan must be complete (the premortem exists to avoid misses).

### 6. Run unattended
```bash
.nightshift/nightshift.sh
```
No env vars needed — the engine reads `.nightshift/config`. It executes each task,
tests before committing, defers/splits failures, halts after `CIRCUIT_MAX` consecutive
failures, and **pauses + resumes across the 5h usage limit** (not counted as failures).

### 7. Morning handoff
At run end the engine writes `SUMMARY.md` (Done / Needs-you / Decisions / Next / how to
review) + live `STATUS.md` + `.nightshift/logs/`. To regenerate on demand ("I'm awake"):
```bash
.nightshift/summary.sh .nightshift/tasks.json
```
Review `SUMMARY.md`; act on `QUESTIONS.md`; re-queue deferred tasks (set status back to
"pending") or split them as suggested.

## Hard rules (never bypass)
- Throwaway branch only; never `main`/`master`. Clean baseline required.
- Official `claude` CLI only (ban-safe): no client spoofing, no account rotation, no 24/7.
- Secret-deny + test-gate + irreversibility gate always on.
- Exactly one approval gate (after planning). Do NOT add per-task prompts — that defeats unattended runs.

## Caveat
The 5h-limit detection (`LIMIT_PATTERN`) is unverified against the real CLI message; the
wait (`RESET_WAIT`) is a fixed 5h fallback, not a parsed reset time. Verify on the first
run that actually hits the limit before trusting long unattended shifts.
