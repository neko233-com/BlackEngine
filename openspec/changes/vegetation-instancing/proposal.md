## Why

Fields, reefs and forests need the same seeded positions on reload. The renderer needs stable identities, a bounded set of visible groups and root-preserving motion rather than a new physical entity per leaf.

## What Changes

- Add an optional Wang SDK for seeded multi-species patches, editable elevation and density, slope constraints, wind or current, frustum rejection and distance LOD.
- Expose reusable species and LOD buckets containing indices into a stable instance array.
- Include an original seagrass and kelp preset and headless integration with the engine's existing wind field.

## Impact

No asset downloads, renderer change or project dependency required. The base package imports no backend. Hosts own terrain data, meshes, actual draw calls and animation time.
