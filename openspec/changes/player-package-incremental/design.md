## Context

Module packaging stages project files and a generated entry, validates the portable import graph, computes a content key, then builds or checks the archive and produces its inventory. Each guarded command includes its own host startup and cleanup.

## Goals / Non-Goals

Measure identical ModuleGarden inputs and preserve strict verification. The sample excludes platform export, installation and runtime activation.

## Decisions

Time complete guarded calls, recording tool preparation, package graph, archive compiler and receipt work separately. Keep compiler and WBC caches inside an active test lease. Use unique output directories so a hot build and a repeated-output verification are measured separately.

The largest repeated cost was launching ModulePack. A warm build now invokes it twice for the sample project.

1. `stage` already produces both the checked plan and the generated entry. Set the generated TOML aside during framework staging and restore it before inspecting the compiler graph. The standalone `plan` command stays available.
2. Under the existing exclusive slot lock, copy and check both cached files against the slot's SHA-256 values. `probe` computes the same full input key as `key`, using the portable graph, compiler and host, target, staged manifests and reachable sources. Only a key match can run the shared receipt generator against the copied pair. The receipt always reflects the current build number. Key misses compile and use the same generator. If a cached probe fails, re-audit the graph independently before any rebuild.

## Risks / Trade-offs

Changes to the tool invocation order must preserve framework staging and the archive lock. Cache hits must still verify the staged sources, image, pack and current policy before publication. Avoid attributing guard overhead to compiler CPU time.

The lock now includes staged input hashing. A changed key also incurs a bounded copy and hash of the previous pair when available. Contention and large archives were not measured. This avoids a second guarded process on a valid hit without changing cache formats or the atomic publication sequence.

## Reproduction

Run in pwsh from the engine root. The sample always targets the macOS gameplay archive, with the local compiler running on the host. Both commands run only their named test. Each creates and closes a private lease for its own tool cache, WBC slots and outputs.

```powershell
$env:WANG_EXE = (Get-Item ../wang/target/aarch64-apple-darwin/release/wang).FullName
pwsh -NoProfile -File ./scripts/test-build-cache.ps1 -WbcSample
pwsh -NoProfile -File ./scripts/test-build-cache.ps1 -WbcInputs
```

The two samples used the same instrumentation and unedited `examples/ModuleGarden` at `high`. The baseline was recorded before combining the guarded calls. Each series used a cold build and one discarded warmup, followed by five hits into new directories on macOS arm64. All three published files matched their cold reference byte for byte within each series. Compiler SHA-256 was `a23b5bd2adfd997ef7684976e0dd28eb9143214fb8d9b9ce9ef1d41af8b01b9e`. Both series produced WBC SHA-256 `84c9ee14e1a98760a7543d9d884860884fc3e20ca52aded451a44431285487ae`.

| Warm wall time in ms | Before | After |
| --- | ---: | ---: |
| Complete build median | 1939.70 | 1183.78 |
| Native ModulePack cache lookup and preparation | 13.72 | 14.42 |
| Plan and stage, separate calls then combined | 371.45 + 373.04 | 384.91 |
| Validated portable package graph | 383.74 | 380.95 |
| Key and verified inventory, separate calls then combined | 376.81 + 372.98 | 375.93 |
| Archive compilation | 0 | 0 |

Before, individual warm builds took 2003.65, 1939.70, 1906.66, 1904.72 and 1958.95 ms. After, they took 1183.78, 1191.15, 1179.34, 1157.24 and 1207.14 ms. The median fell 755.92 ms (38.97%). Phase medians include startup and guard cleanup, and need not sum to the overall median. The single cold archive compilation took 389.92 ms before and 398.39 ms after. The sample supports no conclusion about cold compilation, Windows, Linux, device packaging, signing or installation.

`-WbcInputs` confirmed an excluded edit hit, a build-only edit regenerated the inventory, and changing Combat from 20 to 37 forced compilation without replacing a distinct output. A damaged cache image was rebuilt, and removing the declared Combat import while retaining its file was rejected. A separate temporary framework fixture yielded matching WBC receipts through gameplay-only and Player-entry staging, passed compatibility preflight and recompiled on a reachable framework edit. No platform executable was built.
