## Why

The fixed-step fighter has a procedural sword arm and the GLB reader exposes accessors. A player project still cannot use a whole animated skin through the default combat entry. The existing Animator also fails ownership checking.

## What Changes

- Repair the Animator ownership boundary and its direct timeline/physics consumers. Keep deterministic sampling and avoid copying the machine on each step.
- Decode an embedded skinned GLB, validate references and sample joint transforms, including interrupted transitions, using preallocated actor state.
- Use an original animated asset in ChronoArena. Bind accepted movement, cuts, cancellation, parry and counterattack to clips. Render weighted vertices, their cast shadow and weapon-linked cues in the HD player.
- Share import checks between Agent CLI and native playback. Verify the GUID-bound object before opening the player window.
- Keep pose slots, material validation and resource lifetime in an optional desktop renderer. Preserve the real-time substep remainder across short stalls.

## Capabilities

### New Capabilities

- `glb-character-combat` covers import, runtime playback and evidence for the character pipeline.

## Impact

Core animation, the vendored glTF package, ChronoArena content and player, incremental validation and interface documentation. Existing replay input and combat balance stay fixed.
