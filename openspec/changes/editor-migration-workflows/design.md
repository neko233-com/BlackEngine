## Context
Retain the native Wang editor and document transactions. No edits to user projects or the runtime.

## Goals / Non-Goals
Keep actions local and reversible. Do not emulate unavailable components or advertise pixel parity.

## Decisions
Separate keyboard focus from view visibility and the Inspector document. Keep authoring rotation storage in radians. Clip preview zoom to its Game surface. Use bounded Project search outside collapsed view rows. No project code execution.

## Risks / Trade-offs
Native capture/child windows require foreground validation; headless checks alone are not sufficient. Maintain existing visible command paths.
