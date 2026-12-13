## Context
Scene readers already validate and resolve transforms before cooking. An empty object may parent geometry, and inactive nodes need to remain editable.

## Goals / Non-Goals
Exclude disabled branches from generated geometry and bindings, without changing the player ABI. No runtime activation, visibility-mask coupling, or 2D schema changes.

## Decisions
Seed each row with a strict local boolean and derive effective activation with the existing bounded ancestor stack, including for empty nodes. Retain all rows in both reader modes. Filter at cook, query and player boundaries. Keep inactive GLB inputs in dependency hashes and validate referenced layouts while assembling only effective geometry.

## Risks / Trade-offs
The primitive cursor must match Wang output exactly when skipping hidden primitives next to models. Check byte equality against physically pruned scenes. Inactive GLBs still incur source I/O and validation, but not transformed vertex emission or triangle budget.

Use isolated Edge contexts and a loopback server. The disabled run uses the original package. The enabled control substitutes only its independent mesh and corresponding HTML digest, in memory. Compare the first GPU texture at dt=0, bound the delta from the projected disabled cube, and check an active sibling. This is an opt-in hardware gate, not a shipped readback or a frame-rate benchmark.
