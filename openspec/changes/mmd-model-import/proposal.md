## Why

Artists need to inspect PMX and PMD assets in a project without running model scripts, launching an external converter or coupling the editor to the animation player.

## What Changes

- Add a standalone Wang package for bounded, data-only import.
- Expose project inspection, GUID assignment after validation, editor mesh preview and a shared skinned mesh adapter.
- Keep physical simulation, authored motion, material textures and bind pose support separately observable.

## Impact

New `wang-mmd` package and engine adapter. The existing glTF import path stays available.
