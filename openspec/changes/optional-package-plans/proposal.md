## Why

A team selecting a model reader, UI component or 2D renderer must see which files and exact versions it needs and whether its existing project conflicts with them. A catalog entry alone does not establish that a dependency loads.

## What Changes

- Provide local package listing, deterministic dependency proposals and separate lock and cache verification.
- Exercise a small 3D, 2D and UI combination through the real compiler graph.
- Preserve callers' existing manifests. No automatic installation, Git access or dependency hooks.

## Impact

The commands use the Wang package contract. They remain separate from asset collections and engine plugins.
