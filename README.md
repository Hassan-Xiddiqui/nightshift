# Nightshift

An autonomous "night-shift worker" for coding. From a single `/nightshift` invoke it plans
a goal into small tasks, then works them **unattended** via the official `claude` CLI —
implement → test → commit each, defer or split failures, wait out the 5-hour usage limit and
resume — and leaves a morning `SUMMARY`. You approve the plan once; it does the rest.

## Install (Claude Code plugin)

```text
/plugin marketplace add <owner>/nightshift
/plugin install nightshift@nightshift-tools
```

Then, inside any project:

```text
/nightshift
```

## Requirements
- The official **Claude Code** CLI, installed and logged in (Nightshift drives it; it does not replace it).
- **git**, **jq**, and a POSIX shell — on Windows use **git-bash**.
- A project with a **test command** (so a task's success can be verified).

## What one invoke does
1. Installs the engine into your project if missing (throwaway `.nightshift/`).
2. Detects your test command; creates a **throwaway branch** (never `main`).
3. Reads your project's docs (`README`, `CLAUDE.md`, `docs/**`, any `*.md`, or a doc you name) for context.
4. Plans the goal into ≤30-min tasks with a premortem, and **asks you to approve once**.
5. Runs unattended: each task → test → commit; failures retry then defer/split; halts after
   repeated failures; pauses and resumes across the 5-hour usage limit.
6. Leaves `SUMMARY.md` (done / needs-you / decisions / next / how-to-review), `QUESTIONS.md`,
   a live `STATUS.md`, and run logs.

## Safety (always on)
- Throwaway branch only; refuses `main`/`master` and a dirty baseline.
- Never commits secrets (`.env*`, keys, `secrets/**`); never commits broken or no-op work.
- Tests must pass before a commit.
- Official `claude` CLI only — no client spoofing, no account rotation, no 24/7.

## Configuration
Settings live in `.nightshift/config` (test command, autonomy tier, circuit breaker, per-task
timeout, etc.). See `.nightshift/config.example`.

## Verify the engine
```bash
.nightshift/selftest.sh   # 33 assertions across every feature (uses a mock, no quota)
```

## Status & caveats
- **Local-first**, shell-based. Polished cross-platform packaging is still in progress.
- The 5-hour-limit detection is hardened against the real CLI's limit strings and its
  pause/resume is verified in simulation, but a **live** quota hit hasn't been observed yet.
- `RESET_WAIT` is a fixed fallback wait, not a parsed reset time.
