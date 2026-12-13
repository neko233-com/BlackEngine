## Why
VFX1 exposes particle samples but not a consumer. A packet alone cannot verify projection, overlay placement or blending.

## What Changes
Add an optional pure Wang projection and draw package, software reference path and a Windows native GPU example. No changes to VFX1, the classic pool, automatic player packaging or external repositories.

## Capabilities
### New Capabilities
- `vfx-render`: Project, clip, order and composite VFX1 billboards.

## Impact
New particle module, local package, dedicated tests and documentation. Only the Windows example requires wang-gui.
