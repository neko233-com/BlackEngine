## Why

The engine and Windows editor diverged on separate feature branches. A clean checkout needs a single project schema, matching player tools, and reproducible 2D and 3D templates.

## What Changes

- Merge both histories under BlackEngine and provide a single Windows entry point.
- Add movable panel groups to the 2 by 3 workspace, shared styles and flex layout.
- Bound child processes and temporary storage, and distinguish offline replay from a GPU startup.

## Capabilities

### New Capabilities

- `integrated-editor` covers private dependencies, layout, styles and validation.

### Modified Capabilities

None.

## Impact

The editor reads local packages under packages/. The old GDI tool remains under the sandbox command. Portable artifacts are built from a single checkout.
