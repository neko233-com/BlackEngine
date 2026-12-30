# Asset-library reusable source authority migration

Target: Wang1.0.11, BlackEngine >=0.5.0, independently versioned package
entries and real immutable dependency locks. No duplicate implementation,
out-of-package installed entry, ignored manifest field, or legacy fallback.

## Actual checkpoint

- Single SIMD policy source now resides in
  `packages/asset-library/simd-policy`, own version0.1.0, exact immutable
  [simd-policy-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/simd-policy-v0.1.0)
  commit de884d375fc5a5e340c6a215de26e807131943b4. Actual moved two
  tests and affected Gzip eight tests passed Source/WBC/native each,
  independent exact installed source API strict0.
- Existing Gzip implementation remains the sole tracked source at
  `packages/asset-library/src/Gzip.wang` until safe reverse migration.
  Candidate own `blackengine-gzip` version0.1.0 package was verified
  independently by replacing precisely its one file-import declaration
  with named `import SimdPolicy;`, then using the actual stable
  `git_package` tag dependency and official generated v3 lock.
  [Actual candidate gate](https://github.com/neko233-com/BlackEngine/actions/runs/52794384628)
  strict zero and original eight cases in all three modes; exact lock
  ffe1ca65600e9d9cbdcd8292e51bf99f7dba999ce181a622cff690891970f7cb,
  source receipt in bounded artifact. It is **not yet a published Gzip
  package/tag** or a second source authority.
- Fbx/Gzip/Rig/Mesh/Cache/Stream original source cohort
  [actual gate](https://github.com/neko233-com/BlackEngine/actions/runs/52780924582):
  26 Source/native, 23 WBC; three exact FbxStream cases unsupported
  `Open / File::Close / File::Window` non-scalar file-handle graph.
  Do not convert that red to a simulated success.

## Real reverse-owner scope

Historical immutable source path graph gives nine direct Gzip importers
and 453 transitive source files across 16 nearest manifests. This is
an upper-bound source/path inventory, not sixteen proven active package
entry dependency graphs. Current public manifest/lock bytes checked at
f30206090a9e407b2b16c7db02550466114f3c53:

| Owners | Actual dependency state |
|---|---|
| asset-library, image-view, Dungeon2D, ui-presets, video | no declared dependencies; some references live only in tests/examples |
| engine root, text-animation | current v3 locks, Spine2D1.1.0 / GuiInput respectively |
| ChronoArena, HandCanvas, ModelStudio, Dungeon2D/demo, skinned-mesh | historical Gui v0.7.0 and lock v2; current typed GUI graph not qualified |
| editor, TidalGarden, FPS window, tests | historical mixed local+Git lock v2; current ordinary mixed graph must be redesigned, not fabricated |

In Wang1.0.11, a raw file import uses the caller package manifest; the
presence of a nested manifest does not grant its named dependencies.
Move Gzip before its actual owner graph is ready and the named SimdPolicy
import becomes unresolved in raw consumers. Conversely, blindly adding
it to every nearest owner would invent dependencies for root APIs that
only have an optional example using Gzip.

## Coherent migration order

1. Inventory package **entry and selected test/example closure**, then
   split real independent example/test owner roots where appropriate.
   Preserve old frozen manifests/locks and explicitly identify old GUI
   or mixed-graph blockers; no broad string replacement.
2. Prepare a single coherent source move for sole Gzip implementation
   and original tests, checked direct file paths and current staging
   inventories, exact package manifest+sidecars+actual generated lock.
   Each active consumer must have a supported declared dependency graph
   before public move; preserve existing qualified owners. Historical
   signed/template source lock remains historical, not current proof.
3. After actual source+external installed proof, publish independent
   immutable Gzip own source tag. Migrate direct current consumers to
   real named Gzip versioned dependency and exact v3 lock. Do not add a
   wrapper that hides another implementation or pretends to re-export
   nominal types.
4. FbxCore uses real named Gzip package. FbxMesh/Rig/Cache/Stream each
   require the exact sole FbxCore type authority; no duplicated type
   definitions or source copies. Current Stream WBC capability gap
   remains explicit until actual language/provider support.
5. Continue bounded affected tests with exact semantic plans, actual
   package acquisition and cross-file consumer proof. Independent
   source/test scopes such as current AnimGirl linked headless graphs
   can progress without pretending these are portable installed packages.
