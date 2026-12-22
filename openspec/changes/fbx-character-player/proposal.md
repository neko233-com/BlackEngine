## Why

An extracted model alone cannot demonstrate a working character pipeline. The real Demo3D player needs to load a locally supplied FBX rig, skin it, play clips and show its materials in motion.

## What Changes

- Read bounded binary FBX 7400 nodes, geometry, material references, clusters and single-layer motion in Wang.
- Render a local UnityChan model using the existing Demo3D player, level, input and depth buffer. Keep character assets out of the checkout.
- Add native HD and 4K checks for animation, compositing and frame intervals.

## Capabilities

### New Capabilities

- `fbx-character-player` covers imported character playback on the native desktop path.

## Impact

Changes are confined to the asset library and the ChronoArena native example. Existing asset indexes, GUI locks and default player selection remain unchanged.
