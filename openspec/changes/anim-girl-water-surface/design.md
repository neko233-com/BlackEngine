## Context

The supplied FBX contains poses and a rig. The existing template has a fixed clock, static traced visibility, picking and localized camera events.

## Goals / Non-Goals

Keep the original textures and rig, retain camera and dialogue, validate the interaction in the native player. Use a bounded surface and ballistic drops rather than a volumetric fluid solver.

## Decisions

- Studio owns ray-plane water, wave shading and sky. Walk owns joint motion, foot contacts and matching picking. Surface owns reusable fixed-point particles and leg contact records. The character shader owns the cel palette and wet fabric response.
- Reject occluded water clicks by testing the nearest visible character first. Drive water from the same fixed tick as cloth. Use a fixed pool and deterministic retirement.
- Measure model load time independently of shader compilation, drawing and presentation. Revalidate cache data and recover from corruption.

## Risks / Trade-offs

Rest coordinates and approximate leg volumes can diverge under large pose changes. Benchmark numbers apply to this device and this model.
