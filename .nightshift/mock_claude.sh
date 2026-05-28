#!/usr/bin/env bash
# Mock of `claude -p` for testing the loop WITHOUT real Claude Code.
# Normal: "does the task" by writing a file (real git diff).
# Test hooks (env vars) let us exercise Phase 1 safety features:
#   MOCK_FAIL=1    -> exit 1 (drives the failure ladder + circuit breaker)
#   MOCK_LIMIT=1   -> print a usage-limit message ONCE, then behave normally on resume
#   MOCK_SECRET=1  -> write a .env file (drives the secret deny gate)
#   MOCK_NOOP=1    -> produce no file change (drives the no-op commit guard)
prompt=""
while [ $# -gt 0 ]; do case "$1" in -p) prompt="$2"; shift 2;; *) shift;; esac; done
title=$(printf '%s\n' "$prompt" | grep -m1 '^Task: ' | sed 's/^Task: //')
slug=$(printf '%s' "$title" | tr '[:upper:] ' '[:lower:]_' | tr -cd 'a-z0-9_')

# Marker lives OUTSIDE the repo so the engine's clean_tree can't delete it
# (a real usage limit clears by time, not by a file in the work tree).
MOCK_MARKER="${MOCK_MARKER:-${TMPDIR:-/tmp}/ns_mock_limit_done}"
if [ "${MOCK_LIMIT:-0}" = "1" ] && [ ! -f "$MOCK_MARKER" ]; then
  touch "$MOCK_MARKER"
  echo "[mock-claude] Usage limit reached — resets at 9:00am. Try again later."
  exit 0
fi

if [ "${MOCK_FAIL:-0}" = "1" ]; then
  echo "[mock-claude] simulated failure for: $title" >&2
  exit 1
fi

# Title-based marker: a story titled with "[fail]" fails (lets one queue mix pass+fail).
case "$title" in
  *"[fail]"*) echo "[mock-claude] simulated failure (title marker): $title" >&2; exit 1;;
esac

if [ "${MOCK_SECRET:-0}" = "1" ]; then
  echo "SECRET=do-not-commit" >> .env
  echo "[mock-claude] (secret hook) wrote .env for: $title"
  exit 0
fi

if [ "${MOCK_NOOP:-0}" = "1" ]; then
  echo "[mock-claude] (no-op hook) made no changes for: $title"
  exit 0
fi

mkdir -p src && echo "// implemented: $title" >> "src/${slug:-task}.txt"
echo "[mock-claude] implemented: $title"
