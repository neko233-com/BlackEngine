## Context

The project contains two distinct surfaces: demo gameplay settings and an engine scene. Coauthoring may involve concurrent external edits.

## Goals / Non-Goals

Wang GPU docking-style workspace, real local scene inspection and controlled game process launch. No WebView, Unity code, binary compatibility, or simulation of live game graphics using a thumbnail.

## Decisions

Use a fixed manifest contract, raw file revisions, per-document draft and history, guarded sibling-file replacement and polling to catch missed changes. Wang GPU viewport shows authoring geometry. Use the trusted engine installation for external player preview, test, build and play via argument vectors. Agent CLI shares the same validators and save path. Refuse symlinked sources.

## Risks / Trade-offs

Launching a build executes project code; do not do it on open. Uncooperative file writers cannot be made transactional across multiple files. Game preview frames represent the last recorded replay, not a live session.
The independent wang-gui/ toolkit exposes platform-neutral controls and a native Windows OpenGL backend. Only visible rows are drawn; filter before slicing. The game panel uses a searchable, virtual device list with explicit orientation. Other operating systems need a tested backend before any compatibility claim.
