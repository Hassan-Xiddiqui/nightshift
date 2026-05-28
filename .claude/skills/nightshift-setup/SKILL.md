---
name: nightshift-setup
description: Use when first installing or setting up the Nightshift autonomous task loop in a project — verifies prerequisites (git, jq, claude CLI, git-bash), writes the engine files, fills in project context, and runs a free dry run. Triggers on "set up Nightshift", "install Nightshift", "Part 2 setup", or a fresh repo that has CLAUDE.md but no working .nightshift engine yet.
---

# Nightshift — Setup (one-time)

Goal: get a project ready to run the Nightshift loop, ending in a successful free dry run. Follow Part 2 of CLAUDE.md exactly. Do NOT start a real autonomous run during setup.

## Runtime assumption
This project's engine is Bash. On Windows it runs under **git-bash** (Git for Windows), not PowerShell. Verify git-bash is the shell before running `.sh` files.

## Steps (do in order, stop on any failure)

1. **Verify environment.**
   - Confirm inside a git repo: `git rev-parse --is-inside-work-tree`. If not, tell the user and offer `git init` — do not init silently.
   - Confirm `jq` installed: `command -v jq`.
   - Confirm `claude` CLI installed and logged in: `command -v claude`.
   - Confirm running under git-bash (`uname` returns MINGW*/MSYS*) or WSL. If only PowerShell, stop and tell the user the engine needs git-bash.
   - If anything missing: report exactly what to install, then stop.

2. **Write engine files** into `.nightshift/` from the CLAUDE.md Appendix (only if missing or the user asks to regenerate):
   - `.nightshift/nightshift.sh`, `.nightshift/mock_claude.sh`, `.nightshift/tasks.json`.
   - Keep `CLAUDE.md` at the repo root (claude auto-loads it).

3. **Make scripts executable:** `chmod +x .nightshift/nightshift.sh .nightshift/mock_claude.sh`.

4. **Detect stack + test command.** Inspect the repo (package.json, pyproject, go.mod, etc.). Fill in Part 1 "Project context" (Stack / Test command / Conventions). **Show the diff and ask the user to confirm before saving.**

5. **Baseline check.** Confirm a clean working tree and that the test command currently passes. If tests fail, stop and report — do not proceed.

6. **Dry run (no quota used).** On a throwaway branch:
   ```bash
   git switch -c nightshift-test
   TASKS_FILE=.nightshift/tasks.json CLAUDE_CMD=".nightshift/mock_claude.sh" .nightshift/nightshift.sh
   ```
   Report: tasks run, dependency order, commits created, final statuses.

7. **Report health + the exact real run command.** Hand the user the supervised real-run command (see nightshift-run skill). Do NOT run a real job. Never use `--dangerously-skip-permissions`. Never touch secrets.

## Guardrails
- Never run a real autonomous job during setup.
- Never stage or print secrets (`.env*`, `secrets/**`, tokens, keys).
- Always work on a throwaway branch, never `main`/`master`.
