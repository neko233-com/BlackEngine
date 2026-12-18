## Why
Asset references currently depend on path strings with no stable identity. Renames and moves require hand edits, and an agent or editor cannot ask which GUID a file represents. This is a visible Unity workflow gap the goal explicitly calls out.

## What Changes
- Add per-asset `.meta` sidecars with lowercase UUIDv4 GUIDs and CLI commands `be asset ensure|verify|resolve|refs|pin|rename|move`.
- `rename` and `move` keep the GUID and sidecar bytes, rewrite supported project references atomically, rebase references inside the moved document, and reject conflicts or engine-invalid paths before writing.
- Asset graph `scene`/`texture`/`audio` leaves, material layer `source` values, asset catalog `file` entries and scene `.glb` mesh values accept `guid:<uuid>`; `read-graph.ps1`, `tools/texture-import.mjs`, `tools/asset-library.ps1` and `tools/read-scene.ps1` resolve them through sidecars at bake/import time, the Editor scene reader resolves scene GUID meshes during preview, and `pin` converts graph/layer/catalog/scene path references to GUID references.
- Add Editor Project panel GUID footer/copy and validated rename/move prompts backed by a pure Wang sidecar/path parser; confirmed prompts invoke the trusted asset-guid CLI and refresh on completion.
- Add rollback, reference-integrity verification, documentation and conflict tests. Scene/catalog/manifest GUID references and player runtime meta reading stay future work.

## Impact
Project `assets/` metadata, `tools/be.ps1`, new `tools/asset-guid.ps1` and `tools/test-asset-guid.ps1`, docs and interface lock. No runtime player format, template content, packaging, or platform changes.