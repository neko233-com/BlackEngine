## Context
Make fifty different arcade powers playable, not stat variations.
## Goals / Non-Goals
Generate the reviewed 50-power project, render cards, feedback and selection without changing the pinned template.
## Decisions
Main owns generator, HUD, adapter and checks. Author rules only in the independently maintained demo, verify normalized hashes and reject drift.
## Risks / Trade-offs
Reject unsupported assets explicitly. No change to existing project files.
