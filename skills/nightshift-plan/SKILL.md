---
name: nightshift-plan
description: Use when turning a feature request into a Nightshift task queue — converts "build X" into a short design note plus a dependency-ordered .nightshift/tasks.json of right-sized stories with acceptance criteria. Triggers on "plan this feature for Nightshift", "make a tasks.json for X", "break X into stories", or before queueing work for a loop run. This is the Phase 2 lite planner.
---

# Nightshift — Plan a feature into tasks.json (Phase 2 lite planner)

Turn a feature request into a design note and a validated, dependency-ordered `tasks.json`
the user approves before any run. Two approval gates: the design note first, then the queue.

## Settled defaults (Phase 2)
- **Story granularity:** one commit / under ~30 min of work each — small enough for the loop to
  finish + commit in a single task (matches the engine's 30m timeout and no-op guard).
- **Premortem:** always do a short "what could go wrong" pass before finalizing the queue.
- **Design note first:** write `DESIGN.md`, get approval, THEN generate `tasks.json`.

## Workflow

### 0. Gather context (read the project's own docs first)
Before planning, build context from the project itself so nothing is missed:
- Read every Markdown doc in the project: `git ls-files '*.md' '**/*.md'` (or glob `**/*.md`,
  skipping `node_modules`/`vendor`/`.git`). Prioritize `README*`, `CLAUDE.md`, `docs/**`,
  `ARCHITECTURE*`, `CONTRIBUTING*`, and any `*.md` the user names explicitly.
- If the user points to a specific doc/spec ("plan from docs/spec.md"), treat that as the
  primary source and still scan the rest for supporting context.
- Use this to ground the plan in the project's real conventions, stack, and goals.

### 1. Restate & scope
Restate the feature in 1–2 sentences, grounded in what the docs say. Confirm the
**autonomy tier** (strict / balanced / autonomous) and any constraints. One question at a time if unsure.

### 2. Design note → `DESIGN.md` (GATE 1)
Write a short `DESIGN.md`:
- **What** we're building and **why** (1 short paragraph).
- **Approach** within the existing stack (libraries, structure — stay in-stack).
- **Premortem:** top 3–6 likely failure modes / edge cases, each with a one-line mitigation.
  Fold mitigations into story acceptance criteria.
Show it and **wait for the user's approval before generating the queue.**

### 3. Generate `tasks.json`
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
- `id` unique string; `priority` lower runs first.
- `deps` = ids that must be `done` first (engine only picks a task once all deps are done). No cycles.
- `acceptance` = concrete, verifiable checks (test-shaped), non-empty. These are how the loop and
  the user judge "done" — vague goals are not acceptable.
- `status`="pending", `attempts`=0, `commit`=null at creation.
- Each story = one ≤30-min deliverable, independently testable, ordered by dependency then priority.
- Prefer more small stories over few big ones.

### 4. Validate (GATE 2)
Run the validator before showing the queue for approval:
```bash
.nightshift/validate_tasks.sh .nightshift/tasks.json
```
It checks schema, required fields, unique ids, deps referencing real ids, and that there is no
dependency cycle (every story is eventually runnable). Fix any FAIL before proceeding.

### 5. Approve & hand off
Show the validated `tasks.json`. On the user's approval, write it to `.nightshift/tasks.json`
and hand off to the **nightshift-run** skill (free dry run first, then supervised real run).

## Notes
- This lite planner is the seam BMAD augments/replaces in Phase 5 (planning = BMAD,
  execution = Nightshift). The `tasks.json` schema is the contract between the two.
- Do not start a loop run from here — that's the nightshift-run skill, always on a throwaway branch.
