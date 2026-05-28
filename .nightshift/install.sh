#!/usr/bin/env bash
# Install Nightshift into a target git project.
# Copies the engine, seeds config + operating rules + a starter queue, wires
# .gitignore. Idempotent: never overwrites your config or tasks.json.
# Usage: install.sh <target-project-dir>
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"   # this repo's .nightshift dir
TARGET="${1:?usage: install.sh <target-project-dir>}"
TARGET="$(cd "$TARGET" && pwd)"
[ -d "$TARGET/.git" ] || { echo "ERROR: '$TARGET' is not a git repo. Run 'git init' there first."; exit 1; }

mkdir -p "$TARGET/.nightshift"
for f in nightshift.sh summary.sh validate_tasks.sh mock_claude.sh; do
  cp "$SRC/$f" "$TARGET/.nightshift/$f"
done
chmod +x "$TARGET"/.nightshift/*.sh

# Config + starter queue: seed only if absent (never clobber user edits).
[ -f "$TARGET/.nightshift/config" ] || cp "$SRC/config.example" "$TARGET/.nightshift/config"
if [ ! -f "$TARGET/.nightshift/tasks.json" ]; then
  cat > "$TARGET/.nightshift/tasks.json" <<'J'
{
  "feature": "(name your feature)",
  "autonomy": "balanced",
  "stop_condition": "all tasks done",
  "stories": []
}
J
fi

# Operating rules the loop's claude must obey (regenerated each install).
cat > "$TARGET/.nightshift/RULES.md" <<'RULES'
# Nightshift — operating rules (followed on every task in the loop)

You are doing ONE task at a time inside an automated loop. These rules always apply.

## Irreversibility gate (never without human approval)
Never delete data/files outside the working tree, call production/external APIs with
side effects, force-push, rewrite git history, or read/print secrets (.env*, secrets/**,
tokens, keys). If a task seems to require any of these, STOP and say so plainly.

## Work safely
- Stay on the current (throwaway) branch; never touch main/master.
- Implement ONLY the task you were given; meet its acceptance criteria.
- Keep the change small and reviewable; no unrelated edits.

## Autonomy tier (passed in each task prompt)
- strict — implement only; no new deps, no approach/scope changes; if unclear, say blocked.
- balanced — may pick libraries/structure in-stack, make reversible calls; state choices; defer approach/scope.
- autonomous — may choose approach and adjust scope toward the goal; state every non-trivial decision.

## When blocked
Say so plainly and explain why. The loop defers the task and moves on. Never loop forever
retrying the same failing thing.
RULES

# .gitignore: keep run ephemera out of commits.
gi="$TARGET/.gitignore"; touch "$gi"
for line in ".nightshift/logs/" "STATUS.md" "SUMMARY.md" "QUESTIONS.md"; do
  grep -qxF "$line" "$gi" 2>/dev/null || echo "$line" >> "$gi"
done

echo "Nightshift installed into: $TARGET"
echo "Next: edit .nightshift/config (set TEST_CMD) and .nightshift/tasks.json, then run /nightshift."
