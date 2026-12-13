## Context
A similar layout does not ensure familiar inputs, focus, cancellation or persistence.
## Goals / Non-Goals
Implement and audit Scene orientation, Game preview controls, component actions and workspace behavior on the supplied 7000.0.0a21 split and classic references.
## Decisions
Independent lanes: scene_tools + scene, game_toolbar + duo, component_menu + material; root owns workspace dispatch, layouts and final integration. Preserve project documents across camera, layout and viewport-only operations.
## Risks / Trade-offs
Separate headless checks from real gestures and pixels. No change to existing project files.
