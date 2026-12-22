## Context

Keep the local rig, mesh, lighting and water interactions. The other authored take has a low pelvis and cannot be blended into standing gestures without reblocking.

## Goals / Non-Goals

Preserve limb lengths and planting through interruptions, reduce measured submission overhead and avoid repeated sky generation. Deliver reusable APIs with one integrated player. Other games and platforms need independent validation.

## Decisions

- The action layer reuses pose state and velocity across requests. Walk owns fixed-tick foot plants. Picking and rendering consume the same skinned result.
- DrawBatches owns adjacency and ordering. Instances share geometry but sample separate bone palette rows. Dynamic water spray uses contiguous ranges.
- Water owns the fixed point height grid and reusable events. The world camera renders the sky and ocean. Transparent spray, dialogue and HUD use a shared ordered stack.

## Risks / Trade-offs

Compatibility profile GL extensions vary. Record driver behavior and present wait separately. Keep cameras and HUD controls independent of physics time.
