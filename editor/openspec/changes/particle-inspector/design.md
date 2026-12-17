## Context

The GPU player owns an optional assets/particles.json. This independent fixed path is not a scene node or part of game.settings.json. A missing file means no effect.

## Goals / Non-Goals

Author and validate the engine's blackengine.particles/1 schema in a native modal. Show a swatch and explanatory schematic, not a simulated player. Do not auto-build, issue Live updates, or execute project code.

## Decisions

- Tools is scoped to GPU projects. Store enabled and Canvas explicitly, locking Canvas on in 2D. New 3D configurations use world space. Existing disabled settings remain editable.
- Require all 11 fields, unique names, literal booleans, bounded decimal integers and exactly six hex digits. The 4096-byte, no-BOM input subset is ASCII (all defined fields are ASCII).
- Keep at most 49 draft revisions, independent of the scene and game documents. Closing or reloading a dirty draft requires explicit confirmation. Show errors without applying invalid fields.
- Under the existing editor mutex compare a bounded, single-link snapshot against the original raw SHA-256, then atomically publish the staged draft. Creation never replaces an existing path. Distinguish missing from unreadable or linked files.

## Risks / Trade-offs

- Non-cooperating writers can still race a final path check. The guard detects conflicts at save time and serializes participating editors, not arbitrary filesystem actors.
- The diagram is illustrative. Rebuild or restart Play on Windows for actual effects.
