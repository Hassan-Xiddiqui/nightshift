---
name: nightshift-plan
description: Use when turning a feature request into a Nightshift task queue — converts "build X" into a short design note plus a dependency-ordered .nightshift/tasks.json of right-sized stories with acceptance criteria. Triggers on "plan this feature for Nightshift", "make a tasks.json for X", "break X into stories", or before queueing work for a loop run. This is the Phase 2 lite planner.
---

# Nightshift — Plan a feature into tasks.json

Turn a feature request into a design note and a populated `tasks.json` the user approves before any run.

## Output 1 — short design note
A few plain sentences: what we're building, the approach within the existing stack, and the main risks. Save as a file for the user to review FIRST if they want (optional premortem: list the top edge cases / failure modes).

## Output 2 — tasks.json
Match this schema exactly:
```json
{
  "feature": "<short name>",
  "autonomy": "balanced",
  "stop_condition": "all tasks done",
  "stories": [
    {"id":"1","title":"<imperative, one deliverable>","priority":1,"deps":[],"acceptance":["<verifiable check>"],"status":"pending","attempts":0,"commit":null}
  ]
}
```

Field rules:
- `id` — string, unique.
- `priority` — lower runs first.
- `deps` — array of ids that must be `done` first; the engine only picks a task once all its deps are done.
- `acceptance` — concrete, verifiable checks (ideally test-shaped), not vague goals.
- `status` always `"pending"`, `attempts` `0`, `commit` `null` at creation.
- Top-level `autonomy` — strict / balanced (default) / autonomous.

## Story sizing
- One deliverable per story; small enough that Claude can finish + commit it in one task with a real diff.
- Order by dependency, then priority. No cycles.
- Each story must be independently testable against its acceptance criteria.
- Prefer more small stories over few big ones — the loop commits and journals per story.

## Process
1. Restate the feature in 1–2 sentences; confirm scope and autonomy tier with the user.
2. Draft the design note (+ optional premortem).
3. Draft `stories` in dependency order with crisp acceptance criteria.
4. Show the user the full `tasks.json`; get approval before writing it to `.nightshift/tasks.json`.
5. Hand off to the nightshift-run skill (dry run first).
