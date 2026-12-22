## Why

Game authors need a way to review Unity package contents and move exported art from other editors into a BlackEngine project without loading vendor code.

## What Changes

- Add local art inspection, staging and project import to the existing CLI.
- Decode bounded Unity archives in Wang. Keep source art distinct from assets supported by the existing library.
- Accept portable exports from Unreal Editor. Report unsupported native engine packages.

## Capabilities

### New Capabilities

- `portable-art-import` describes data-only transfer into the existing asset library.

## Impact

The Wang tool lives in packages/asset-library. The be command manages a private working directory and delegates publication to the current library importer. Player, scene, dependency lock and WAL1 formats stay unchanged.
