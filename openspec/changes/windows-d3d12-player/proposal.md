## Why
Offscreen BE2 tests cannot prove that a game can run on Direct3D. Windows players need an explicit choice without duplicating gameplay or update policy.

## What Changes
- Route Windows packaging through a selected presentation adapter and emit only that adapter.
- Add native D3D12 swap-chain rendering of 3D geometry and sprite batches under the existing Windows host.
- Keep the WGL default. Test each backend against the expected API, not just a nonblank image.

## Impact
Windows player build and validation scripts only; no new device advertised to other platforms or to the Editor.
