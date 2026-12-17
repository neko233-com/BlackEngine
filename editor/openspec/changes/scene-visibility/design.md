## Context
The document is flat and keyed by canonical decimal node ID. Actor slots are not parent/child relationships.
## Goals / Non-Goals
Honor H and Shift+H, hierarchy controls and isolation without changing runtime geometry. Multi-selection and nested transforms are not provided by the current document model.
## Decisions
Compile the current mask to two flags on each cached Item when data changes. Do not allocate a filtered geometry list or renumber pick IDs. Game ignores the flags. Muting and isolation do not overwrite saved visibility. Picking remains independent. Local storage uses a digest of project and scene path and bounded data with stable IDs, never geometry or game scripts.
## Risks / Trade-offs
If the cache is missing or invalid show all. Treat unavailable storage as session-only. Keep keyboard focus and document history separate.
## Ownership
Workspace, state and integration by lead; scene render and storage by renderer lane; rows and menu by GUI lane; independent native window interaction by verification lane.

## Regression protocol (Windows x64, native Wang, WGL)

Run each script from the Editor root with `pwsh -NoProfile -File`. Scripts create disposable output under `build/`.

| Script | Oracle |
| --- | --- |
| tests/scene_visibility.ps1 | HWND inputs, nine captures, overlapping red/blue objects, focus and history, per-user restart, malformed state, deletion followed by Save → Undo → Save |
| tests/scene_mask_gpu.ps1 | Scene and unmasked Game pixels, handles, actor labels, orthographic and perspective depth, GLB |
| tests/scene_storage.ps1 | Private storage bounds, link rejection, conflict handling and concurrent writers |
| tests/visibility_matrix.ps1 | Ten separated cubes, two projections, three states per cube (pickable, pick-through, hidden). 2 × 3^10 distinct inputs; ten actual GPU ID queries per input. |

The matrix computes expected targets directly from the input digits. For each distinct visibility subset and projection it compares a 170 × 102 render against a composition of empty and full reference images. The 2,048 image checks and the 1,180,980 queries are **not** extra scenarios. Neither these cases nor the Wang tests constitute 118,098 independent GUI journeys or player installations.

The runner uses 27 sequential processes per projection (2,187 cases each) to bound native working-set growth. The summary records per-projection peak samples, renderer, totals and binary digest. This does not establish a flat long-running memory profile. To replay a failure use the generated `bin/BlackEngine-Editor.exe` in the matrix evidence directory with arguments `ortho` or `perspective`, the reported ternary index and count `1`.
