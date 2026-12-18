## ADDED Requirements

### Requirement: Stable asset identity sidecars
Every regular file under a project `assets/` tree SHALL have a validated `be.asset/1` JSON metadata sidecar with a lowercase UUIDv4 GUID.

#### Scenario: Ensure is idempotent
- **WHEN** the caller runs `be asset ensure PROJECT` twice without changing assets
- **THEN** the first run creates missing sidecars and the second creates none, existing sidecar bytes remain identical

#### Scenario: Invalid identity rejected
- **WHEN** a sidecar is malformed, has a non-v4 GUID, duplicates another GUID, or belongs to no asset
- **THEN** ensure and verify fail without rewriting unrelated sidecars

#### Scenario: Resolve by path or GUID
- **WHEN** the caller resolves a current asset path or its GUID
- **THEN** the same GUID and current path are returned, while wrong case or unknown input fails

### Requirement: Editor Project panel GUID display and copy
When the Editor highlights a project file with a valid canonical `.meta` sidecar, the Project panel SHALL show a read-only `GUID <guid>` strip with a copy action; malformed or missing sidecars SHALL not produce a GUID and SHALL never cause project code execution.

#### Scenario: Highlighted asset with sidecar
- **WHEN** a file under `assets/` is highlighted and its sidecar contains a valid canonical `be.asset/1` record
- **THEN** the Project panel shows the GUID and copying returns that GUID without modifying project files

#### Scenario: Invalid or missing sidecar
- **WHEN** the highlighted file has no sidecar or the sidecar is malformed, oversized, linked or non-v4
- **THEN** no GUID is displayed and copy fails explicitly

### Requirement: Editor rename and move prompt
On an explicit F2 rename or Ctrl+Shift+M move request for a highlighted project asset, the Editor SHALL validate the target as a safe `assets/` path before launching only the trusted `tools/asset-guid.ps1` refactor script, SHALL never execute project code, and SHALL refresh the Project panel after the task completes.

#### Scenario: Valid rename prompt
- **WHEN** a highlighted asset is renamed to a valid file name in the same directory and confirmed
- **THEN** the Editor publishes a rename request with matching project-relative source and target and launches the trusted CLI

#### Scenario: Unsafe refactor target
- **WHEN** the typed target contains traversal, forbidden characters, reserved names, metadata suffix, or equals the source
- **THEN** submission is rejected, no task is launched, and the prompt stays open for correction

### Requirement: Manifest literal-path contract
The project manifest SHALL keep `entry`, `scene`, `graph`, `preview` and `gameplay` as literal project-relative paths; `guid:` values SHALL be rejected by verification and canonical startup scene/graph validation.

#### Scenario: Manifest GUID rejected
- **WHEN** `scene`, `graph` or `preview` in `blackengine.project.json` is set to a `guid:<uuid>` value
- **THEN** `be asset verify` fails explicitly, and `project-graph.ps1` keeps the fixed startup scene/graph contract

### Requirement: Verified path references
The verifier SHALL validate recognized references in the project manifest, asset graphs, material layers, asset catalogs and JSON scenes, and SHALL reject missing or wrong-case targets.

#### Scenario: Reference inventory
- **WHEN** the caller runs `be asset verify PROJECT` or `be asset refs PROJECT`
- **THEN** each reference edge reports its document, field, resolved target and asset GUID when applicable

### Requirement: GUID graph, layer, catalog and scene references and pinning
Asset graph `scene`, `texture` and `audio` leaves, material layer `source` values, asset catalog `file` entries and scene `.glb` `mesh` values SHALL accept `guid:<lowercase-uuidv4>` in addition to relative paths; graph, texture, library and scene readers SHALL resolve GUID references through validated sidecars under the document directory and SHALL reject malformed, duplicate or unknown metadata. `be asset pin` SHALL convert matching graph, layer, catalog and scene path leaves to GUID references atomically. The Editor scene reader SHALL resolve scene GUID meshes through a bounded sidecar index for preview.

#### Scenario: Manual move with GUID leaf
- **WHEN** a graph leaf is pinned to an asset GUID and the asset file plus sidecar are renamed or moved without editing the graph
- **THEN** `read-graph.ps1`, `be asset verify` and subsequent tooling resolve the same GUID to the new path

#### Scenario: Refactor with GUID leaf
- **WHEN** `be asset move` moves an asset referenced by a GUID graph leaf or layer source
- **THEN** the graph or layer is unchanged and the move report counts only rewritten path references

#### Scenario: Layer GUID source
- **WHEN** a material layer source is pinned to an asset GUID and the texture file plus sidecar are moved
- **THEN** `cookTexture`/`texture-import.mjs` resolves the GUID to the new path and tracks it as the dependency

#### Scenario: Catalog GUID entry
- **WHEN** a catalog entry uses a GUID sidecar and the asset plus sidecar are moved before verify/import
- **THEN** `be library verify` and `be library import` resolve the new path with the same SHA-256 key, and invalid/unknown/duplicate GUID or metadata fails explicitly

#### Scenario: Scene GUID mesh
- **WHEN** a scene model mesh is pinned to an asset GUID and the `.glb` plus sidecar are moved
- **THEN** `read-scene.ps1 -InspectModels` resolves the new path, `be asset move` reports zero rewrites, and unknown/malformed GUID fails in both verify and read-scene

#### Scenario: Invalid GUID leaf
- **WHEN** a graph contains an unknown, non-v4 or malformed `guid:` value
- **THEN** both `read-graph.ps1` and `be asset verify` fail explicitly

### Requirement: Atomic rename and move refactoring
`be asset rename` and `be asset move` SHALL preserve the asset GUID and sidecar bytes, rewrite every supported reference to the asset, rebase references inside the moved document, and SHALL fail without partial changes when conflicts, unsafe paths or engine-invalid resulting paths are detected.

#### Scenario: Move referenced model
- **WHEN** a model referenced by scenes and a catalog moves to a new asset subdirectory
- **THEN** the file and sidecar move together, all references use the new relative paths, and verify passes

#### Scenario: Case-only rename
- **WHEN** only the capitalization of an asset file name changes
- **THEN** the on-disk name, sidecar name and supported references update while the GUID stays the same

#### Scenario: Fixed project entry
- **WHEN** the caller tries to rename or move the manifest-fixed startup scene or graph
- **THEN** the operation is rejected before any file changes

#### Scenario: Failed write rollback
- **WHEN** a document write or reference validation fails after the move began
- **THEN** moved assets, sidecars and already-written documents are restored and the project verifies again