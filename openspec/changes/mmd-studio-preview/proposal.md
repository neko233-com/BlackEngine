## Why

A 12 MB production PMX with 116,537 source vertices, 167,896 faces and four 4096² textures passed geometry import but the inspector rejected its geometry. Numbered-only diffuse maps also missed the existing textures directory.

## What Changes

Add bounded, read-only inspection of user-selected PMX/PMD files and complete sets of PNG maps. Carry the same data into native skinned rendering. Keep general scene, GLB, OBJ and default skin budgets independent of the explicit model preview.

## Capabilities

### New Capabilities
- `mmd-studio-preview` supports large textured model inspection.

### Modified Capabilities

None.

## Impact

Wang texture keys, editor inspection, native model viewer, CLI and scoped regressions. No downloaded assets or snapshots enter package sources.
