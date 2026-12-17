## Context

The checked authoring reader validates local poses and linked ancestor paths before any mesh is split between Wang and GLB import. Standalone flat primitives may still be emitted as Wang constants. BE2 requires at least one triangle.

## Goals / Non-Goals

Empty objects group or anchor descendants, retaining stable IDs and editor diagnostics. They do not introduce runtime transform records, dummy triangles, material slots, invisible renderers, or a new ABI.

## Decisions

Require a literal empty mesh tag and reject every renderer-only key by presence. Run normal local and composed pose validation, treating absent spin as false for an empty node even at ID 1. Drop empty rows only after ancestry is resolved for cooking; retain them in diagnostic output. Use the same BE2 path for standalone scenes containing unparented empty leaves. Inspect model and actor bindings only for actual geometry.

## Risks / Trade-offs

An all-empty document is valid to author but not a publishable scene. Fail before replacing previous output. Cache recipes already cover both the reader and cooker; regression tests cover failed edits, signed update recovery and project main scenes.
