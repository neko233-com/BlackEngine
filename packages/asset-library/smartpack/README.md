# BlackEngine SmartPack: deterministic asset package planner

Independent dependency-free Wang package, entry `src/SmartPack.wang`; Wang 1.0.11, BlackEngine >=0.5.0, package version 0.1.0. This is the sole existing planner owner, relocated from the parent AssetLibrary source directory without changing any owner bytes. No duplicate planner or legacy alias remains. The parent AssetLibrary catalog keeps its existing package entry and stable source tag.

SmartPack consumes caller-supplied asset metadata and platform budget configuration, grouping dependencies into deterministic packages/bundles and providing stream order and JSON plan metadata. See [asset manager documentation](../../../docs/asset-manager.md). It does not access actual files, build real bundles, invoke a platform exporter, upload assets, or claim actual packaged sizes/performance.

## Original standalone cases

Run from this package directory with official Wang 1.0.11, CWANG=0:

```text
wang check . --ownership --json
wang test tests/SmartPack.test.wang --strict -j1
wang test tests/SmartPack.test.wang --strict -j1 --wbc
wang test tests/SmartPack.test.wang --strict -j1 --native
```

Actual isolated relocation qualification on Mac ARM64: strict 37 functions/1 module for the model and 44/2 for the original test graph, no diagnostics. All five original cases passed each Source VM, WBC, native (15 executions) first run. The sole test file was changed only via the exact official import refactor (70 `p` to `SmartPackModel` declaration/qualified tokens, no literal/assertion changes). Receipt SHA256 `24a970d861a5c9761be9f263d16ed3867cd6341e6a49c1c5fdd8c14de030d19e`. Independent named installed consumer qualification is separate and not yet claimed. The parent package test suite, Manager/FBX/ArtImport, platform export/submission, actual asset file sizes, UI/renderer and performance remain outside this scope.
