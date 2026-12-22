## Why

BlackEngine scenes currently expose one directional light and a flat ambient term; the existing DynamicGi module is a 2D probe grid and the optional APV package requires authored boxes. Tencent MagicDawn (`DawnUnity_Plugins`) demonstrates a fuller static lighting pipeline: automatic scene bounds and probe placement, sun/sky direct light, multi-bounce diffuse transfer, shadow masks, day/night lighting and directional probes, all consumed as data by the runtime.

## What Changes

- Add a built-in optional `render/AutoGi` module to the engine (no external package or host plugin).
- Default is disabled (`AutoGiConfigDefault().enabled == false`); callers opt in explicitly.
- Derive probes automatically from visible scene meshes and world bounds, with a hard probe/triangle budget and explicit degradation.
- Bake deterministic day/night directional irradiance from sky, the scene directional light, shadow-mask occlusion and multi-bounce diffuse transfer.
- Provide bounded surface sampling, optional directional reflection lookup, shadow factor and automatic per-triangle lightmap atlas with dilation.
- Consume the baked volume/lightmap/shadow/reflection data in `pipeline.RenderSceneGi`/`RenderBandGi`, `Player` and the editor viewport only when explicitly enabled; default frames stay unchanged.

## Capabilities

### New Capabilities

- `automatic-global-illumination`: opt-in automatic CPU probe volume, lightmap atlas, render/Player/editor consumption, sample, reflection and shadow contracts.

## Impact

New module `src/render/AutoGi.wang`, render/Player/editor opt-in hooks, tests, docs and interface lock. No existing default render path, scene format or asset format changes. No C/C++/C# host dependency.
