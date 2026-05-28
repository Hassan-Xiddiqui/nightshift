#!/usr/bin/env bash
# Mock of `claude -p` for testing the loop WITHOUT real Claude Code.
# It "does the task" by writing a file, so there's a real git diff.
prompt=""
while [ $# -gt 0 ]; do case "$1" in -p) prompt="$2"; shift 2;; *) shift;; esac; done
title=$(printf '%s\n' "$prompt" | grep -m1 '^Task: ' | sed 's/^Task: //')
slug=$(printf '%s' "$title" | tr '[:upper:] ' '[:lower:]_' | tr -cd 'a-z0-9_')
mkdir -p src && echo "// implemented: $title" >> "src/${slug:-task}.txt"
echo "[mock-claude] implemented: $title"
