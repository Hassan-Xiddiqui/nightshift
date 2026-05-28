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

# Usage-limit simulation. Fires once (marker outside the repo so clean_tree can't
# delete it — a real limit clears by time, not a file). Trigger via MOCK_LIMIT=1
# (every task until reset) OR a story titled with "[limit]" (hit mid-run on that task).
MOCK_MARKER="${MOCK_MARKER:-${TMPDIR:-/tmp}/ns_mock_limit_done}"
want_limit=0
[ "${MOCK_LIMIT:-0}" = "1" ] && want_limit=1
case "$title" in *"[limit]"*) want_limit=1;; esac
if [ "$want_limit" = "1" ] && [ ! -f "$MOCK_MARKER" ]; then
  touch "$MOCK_MARKER"
  echo "[mock-claude] Claude usage limit reached ∙ resets in 2h 14m"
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
