## 1. Tests before implementation

- [x] Capture failing scatter, culling and motion cases before implementing them.

The first VM run failed to import the unwritten module. After adding scatter, flow and an unfiltered batch pass, 3 of 4 VM tests passed. `DistanceHysteresisAndConservativeFrustum` failed on the first camera change with LOD -1 instead of 0, before distance and frustum rules were implemented.

## 2. SDK

- [x] Implement bounded scatter with stable IDs, editable terrain and density.
- [x] Provide reusable three-LOD batches, conservative frustum culling and root-preserving flow.
- [x] Supply an original two-species marine preset and a headless engine integration.

## 3. Verification

- [x] Run local ownership, VM and native tests. Record commands, budgets, scope and unverified platform boundaries.

Local macOS debug Wang passed ownership and eight tests per VM/native run, including two real Terrain and Wind tests. The Terrain receiver fix resolved three E_BORROW_WRITE diagnostics without changing the public entry points. The VM and standalone native reef example agreed on 108 grass, 21 kelp, 4 visible groups and hash 941388173. The package README documents commands. No graphics device or remote host was exercised.
