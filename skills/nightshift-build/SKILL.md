---
name: nightshift-build
description: Use when building or extending Nightshift itself with the user (interactive development sessions) — enforces the Part 3 phase-by-phase collaboration protocol: restate the phase goal, ask that phase's checkpoint questions and WAIT, keep changes small and shown as diffs, demo against "Done when", then confirm before the next phase. Triggers on "let's work on Phase N", "build the next Nightshift phase", "continue building Nightshift", or any change to the engine/roadmap. Does NOT apply to autonomous loop task runs.
---

# Nightshift — Build it with the user

This skill governs **interactive build sessions** where you and the user extend Nightshift. It does NOT apply when Claude is executing a task inside an autonomous loop run (that obeys Part 1 only).

## The protocol (from CLAUDE.md Part 3)
1. Build **phase by phase, in order.** Phase 0 is DONE. Phase 1 (Unattended safety) is next and TOP PRIORITY.
2. **Before starting a phase:** restate its goal in 1–2 plain sentences, ask that phase's **Checkpoint Questions**, and WAIT for answers. Do not write phase code until the user answers. One question at a time is fine.
3. **During a phase:** keep changes small; show diffs; explain choices in plain language.
4. **After a phase:** demonstrate it against the phase's "Done when" criteria, then ask the user to confirm before moving on.
5. If the user seems unsure, slow down, explain simply, offer a recommendation — never leave them stuck.
6. Update the phase's **STATUS** line in CLAUDE.md as you progress.

## Phase map (current)
- **Phase 0** — Skeleton engine. ✅ DONE.
- **Phase 1** — Unattended safety. ⬜ NEXT, top priority. 5h-limit pause/resume, circuit breaker, scoped staging + secret deny, enforced test gate, retry→decompose→defer ladder, branch isolation check.
- **Phase 2** — Lite planning front end ("build X" → tasks.json). ⬜ (see nightshift-plan skill.)
- **Phase 3** — Observability + morning handoff (SUMMARY.md, live status). ⬜
- **Phase 4** — Polish (autonomy tiers in prompts, QUESTIONS.md, LEARNINGS.md, auto-decompose). ⬜
- **Phase 5** — BMAD integration for planning. ⬜ AFTER Nightshift is complete.

Read the matching phase block in CLAUDE.md Part 3 for its exact "Build", "Done when", and Checkpoint Questions before starting. Ask those checkpoint questions verbatim.

## Settled decisions — do NOT relitigate
Max 5x plan · build-our-own · drive the OFFICIAL claude CLI (ban-safe) · full-night with wait-for-reset (no 90% stop, no account rotation) · Bash core engine · BMAD is a post-Nightshift planning layer (Phase 5).

## Ban-safety (critical, always)
Always drive the official `claude` CLI. Never spoof the client, never use subscription OAuth in a custom client, never rotate/share accounts, don't run 24/7. If usage outgrows the subscription, move to an API key.
