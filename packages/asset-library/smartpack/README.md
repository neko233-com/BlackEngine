# BlackEngine SmartPack: deterministic asset package planner

Independent dependency-free Wang package, entry `src/SmartPack.wang`; Wang 1.0.11, BlackEngine >=0.5.0, package version 0.2.0 (source candidate). This is the sole existing planner owner, relocated from the parent AssetLibrary source directory without changing any owner bytes. No duplicate planner or legacy alias remains. The parent AssetLibrary catalog keeps its existing package entry and stable source tag.

SmartPack consumes caller-supplied asset metadata and platform budget configuration, grouping dependencies into deterministic packages/bundles and providing stream order and JSON plan metadata. See [asset manager documentation](../../../docs/asset-manager.md). It does not access actual files, build real bundles, invoke a platform exporter, upload assets, or claim actual packaged sizes/performance.

## Original standalone cases

Run from this package directory with official Wang 1.0.11, CWANG=0:

```text
wang check . --ownership --json
wang test tests/SmartPack.test.wang --strict -j1
wang test tests/SmartPack.test.wang --strict -j1 --wbc
wang test tests/SmartPack.test.wang --strict -j1 --native
```

Actual isolated relocation qualification on Mac ARM64: strict 37 functions/1 module for the model and 44/2 for the original test graph, no diagnostics. All five original cases passed each Source VM, WBC, native (15 executions) first run. The sole test file was changed only via the exact official import refactor (70 `p` to `SmartPackModel` declaration/qualified tokens, no literal/assertion changes). Receipt SHA256 `24a970d861a5c9761be9f263d16ed3867cd6341e6a49c1c5fdd8c14de030d19e`. Independent named direct branch-installed Source marker actual Linux x64 strict39/2, official v3 lock51d94f83, exact six child files and [run52891532586](https://github.com/neko233-com/BlackEngine/actions/runs/52891532586). Immutable [smartpack-planner-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/smartpack-planner-v0.1.0) freezes the same qualified fe864a41 source; no separate post-tag runtime repeat. The parent package test suite, Manager/FBX/ArtImport, platform export/submission, actual asset file sizes, UI/renderer and performance remain outside this scope.

## Version 0.2.0 source candidate: explicit startup footprint

`StartupFootprint(plan, required)` is pure metadata accounting for the primary startup path. Explicitly supply the required logical asset addresses (one chosen atlas PNG or raw RGBA resource, gameplay, any known first-frame HD, etc.); this does not infer required roots from placement or stream order. Main payload metadata is always counted. Dependency closure is deduplicated per bundle, whole local packages and whole remote bundles are charged once, but unrelated assets merely colocated in an already selected package do not cause their dependency bundles to be selected. Grouped bundle cycles are a finite visited closure, not a loader readiness guarantee. Reaching an independent executable refuses; independent bytes are separate from deferred primary packages.

The result distinguishes `MainBytes`, `StartupLocalBytes`, `StartupRemoteBytes`, `DeferredLocalBytes`, `DeferredRemoteBytes`, `IndependentBytes`, and selected bundle/package names in plan order. `LocalBytes = StartupLocalBytes + DeferredLocalBytes + IndependentBytes` and the remote counterparts sum to `RemoteBytes`. Bounds: 1–64 unique explicit roots, 1–4096 assets and bundles, 65,536 membership/dependency edges; validate exact index/membership/package/size totals, unknown/duplicate roots and missing dependencies, checked signed 64-bit sums. Refusal returns zero accounting and empty selections, no mutation. This is metadata, not exact archive bytes, download time, runtime load order, device performance, or a first-play guarantee. Eager/lazy loading, chosen atlas path and first-frame HD are controlled by the existing runtime/exporter, not by this API.

Actual official Mac ARM64 Wang1.0.11 CWANG=0 first-run strict40/1, original47/2 and startup49/2 zero; original unchanged5 + new4 each Source VM, WBC and native (27 executions). Receipt SHA256 `53d6d2528eb4a414eed725c7d36a320e54e350b6703eea05401e18870318f7f0`. Separate tests `wang test tests/StartupFootprint.test.wang --strict -j1` (also `--wbc`, `--native`). Tiny mandatory/shared closure, whole package accounting, grouped cycle, invalid/alternate and overflow. 0.2.0 manifest/version metadata only after the scoped source and synthetic runtime evidence; no source/test byte change from the qualified development candidate. Independent named StartupFootprint Source marker is pending. v0.1.0 immutable previous scope unchanged. Separate local Node26.15.1 mock runtime two named tests actual 2/2: selected raw atlas gates initialization/first draw and first ordinary choice input (bit16) still reaches the mock game while optional audio is withheld and HD unrequested; selected PNG fallback fails after existing two attempts with no initialized game or draw. [Synthetic test instructions](../../../minigame/tests/README.md). This is existing mock runtime/host evidence only, not actual playable bytes/time, real game, platform, network or GPU.
