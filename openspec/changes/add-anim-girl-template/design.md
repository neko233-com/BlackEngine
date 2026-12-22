## Context

The sibling project consumes the current BlackEngine checkout. Read data from an explicit local root. Do not execute content scripts or use embedded workstation paths.

## Goals / Non-Goals

Measure the actual model with repeatable inputs, full HD and one native host. This does not certify a shipping game or other GPUs.

## Decisions

- The asset library owns FBX limits, selective traversal and dense regression fixtures. ReadMesh checks skipped containers but does not validate omitted payloads. Use Read for the animated scene. Compare mesh outputs on real input in both orders.

- Model.wang resolves geometry and art. Cloth.wang owns fixed ticks and replay. Studio.wang owns the offscreen target and resolve. The player owns camera, character shader, draw batches and measurement.
- Keep client and render dimensions identical. Separate readbacks and warmup from timing. Compare the same scene with post disabled and enabled.
- Fail explicitly on unsupported input or GL errors. Keep the user's source untouched and generated files out of source control.

## Risks / Trade-offs

A single model and a short sample cannot establish sustained throughput. Authored animation, deformation quality and large-scene scaling need separate evidence.
