## Context

BlackEngine uses Y-up scenes and Q8 terrain and wind modules. Vegetation is visual data. It must be possible to load a tile in isolation, change selection each frame and reuse scene-owned rendering buffers.

## Goals / Non-Goals

Bound CPU scatter and selection work per patch, support multiple species, preserve identities across selection and partial density edits, and provide a marine example. No physical simulation, GPU uploader, shader or real-time measurements.

## Decisions

- Assign stable IDs from signed tile coordinates, explicit species ID and local cell coordinates. Sample each candidate separately using integer arithmetic so masking one cell or reordering species cannot move later candidates.
- Interpolate the supplied grid at the sampled XZ and reject unsuitable height and slope. Apply per-cell and per-species density before storing any instances. Return an empty failure if the budget is exceeded.
- Update only leaf-tip offsets from explicit elapsed time and a flow vector. Bound motion for conservative frustum rejection. Keep the root transform fixed.
- Group visible indices by species and three distance bands with hysteresis. Preallocate slots on construction and reuse them on later views. Track frustum exclusion separately from distance state.

## Risks / Trade-offs

Use one selection state per simultaneous view. Independent candidates may overlap. A coarse terrain grid cannot resolve fine obstacles. CPU group counts do not prove GPU instancing or a frame budget.
