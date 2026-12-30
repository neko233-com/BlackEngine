# BlackEngine Agent Rules

## Repository and toolchain
- Develop on the public neko233-com/BlackEngine main branch with the official HTTPS origin. Preserve user changes; do not switch branches, clean, reset, create worktrees, or add submodules.
- Fetch origin/main periodically during long-running work and before finalizing changes; other contributors' PRs may have been merged. Compare the updated remote with local main and inspect relevant changes before continuing. Preserve local edits and do not integrate remote changes when the workspace is dirty or branches have diverged.
- Use the Wang source entry `tools/be.wang`. New tools and tests use Wang. Do not add Python files or a shell dependency.
- Every tracked Wang package declares separate exact target versions in adjacent `wang-toolchain.toml` (`wang-toolchain/1`, Wang 1.0.11) and `blackengine-module.toml` (`blackengine-module/1`, initial requirement `>=0.5.0 <0.6.0`). The declarations are requirements, not qualification or module-version bumps. Stable exact, terminal `X.Y.Z+` minimum and checked comparator ranges are supported; the exact selected engine version is recorded in actual build receipts. Multiple module dependency requirements belong to the actual supported Wang manifest and exact immutable lock (never duplicate selectors in a sidecar). Package SemVer remains independent. Full packaging intersects the declared engine ranges, verifies actual root engine version and verified target compiler/runtime locks before acquisition or build. Do not silently support older Wang or engine versions. Subsequent 0.5.x compatibility requires explicit checked policy.
- Public `BlackEngine-*` repositories and default-private `be-*` projects are separate product scopes; preserve existing repository visibility/default branches and do not publish private project source. Use only authorized free standard public runners for release validation; do not claim unrelated devices or platforms.
- Use the current Wang language directly throughout the engine, editor, generators, templates, tests and examples. Declare immutable bindings with `const`, mutable bindings with `var` and use PascalCase in each annotation segment, including `@Version`, `@Test` and `@Editor.Button`. Keep mutations on the owner. Do not rewrite syntax at build time or adapt dependencies back to obsolete syntax.
- Confirm language support by checking actual source with `--ownership`. The same version string can label a release and newer compiler builds. Verify VM and native execution. Use `wang refactor migrate-syntax` only for read-only audits.
- Use the latest global Wang on PATH via GetWang in `tools/source/Host.wang`. On macOS the managed `~/.local/bin/wang` is also supported. An explicit `WANG_EXE` must work. Never select a sibling build or project-local compiler automatically. Distribution and installed builds must retain their release hash checks.
- Engine owned source and libraries live under this repository's src/, editor/, and packages/. Generic Wang packages and wang-gui remain locked external dependencies. Third party and business add-ons may stay external; business repositories start with BlackEngine-.
- Track the newest compatible stable GitHub Release tag of [wang-gui](https://github.com/neko233-com/wang-gui/releases) with its exact peeled commit. Run `be update-gui` after `be dev` and recheck before finalizing GUI work. Synchronize editor, packages, templates, examples, tests and catalog together. Exclude drafts and prereleases. Do not move tags, silently downgrade, substitute a local copy or follow a floating branch. Offline, run `be prepare-gui --offline` and report that freshness is unverified.
- Run `be gui check` and the affected tests after each GUI update. Keep backend-specific source checks in the locked wang-gui package. Do not reinstate engine-side DLL, backend or GUI version allowlists.

## Owner native toolchain policy

- Every ordinary Wang build, check, test, CI, packaging and target verification explicitly uses CWANG=0 (PowerShell: $env:CWANG = 0; POSIX: CWANG=0 wang ...), including engine, editor, runtime packages, tools/be.wang and generated game projects. Default native means Wang-owned standalone code generation/linking; no user external C/C++ toolchain, SDK setup or toolchain environment.
- Never silently fall back to CWANG=1. Optional external bridge mode 1 is an explicit separate experiment only, not normal CI or a substitute for stock native acceptance. An unavailable stock backend remains an open gate. Preserve exact historical hosted receipts with their actual mode; do not relabel them as stock. Current scope and release hash checks remain intact.

## Code boundaries
- Enable optional SIMD by default when the running target reports a supported baseline. Always provide and test the scalar path. Honor `BLACKENGINE_SIMD=off` and `WANG_SIMD=off`. An explicit enable must never force unsupported instructions. Keep both paths byte-identical for the same input.
- Engine, tools, and tests use Wang. Physics state prefers int64 fixed point; simulation uses fixed ticks and Step never reads wall time or randomness. Identical state and tick sequences must replay identically.
- Rendering may use variable refresh; physics stays fixed rate. Reuse per-frame buffers. Unsupported backends fail explicitly.
- Preserve stable scene IDs and source local transforms. Builds do not rewrite user project identity. Opening a project does not run its code; only an explicit trusted local preview may do so.
- New game UI follows system language and covers Simplified Chinese, Traditional Chinese, and English. Never package credentials or test probes.
- GameObject, Scene, Component, and UI are module directories inside the same engine repository; directory structure does not create separate Git repositories.

## Fast development and verification
- Start with `wang run tools/be.wang -- dev` once. If sync stops because of a dirty workspace or remote issue, inspect the error and preserve user changes.
- Use be impact to select affected cases, then run explicit be test or be unit commands. Run relevant headless checks first. Only run focused visual readback when rendered behavior changes; use Full HD landscape by default and retain PNG evidence.
- Avoid unrelated full matrices. Report actual passes, blocked checks, and unverified platforms without substituting one platform for another.
- Keep plans brief: state the scope and executable acceptance commands. Do not create extra specification files.

## Build, release, and collaboration
- Follow CONTRIBUTING.md and .github/pull_request_template.md for PRs. For CDN delivery changes use `be kiri cdn`. Reuse the successful receipt until a tracked input changes. Skip transport reruns for unrelated or UI-only work.
- HarmonyOS is a selectable build target with configuration export and a project-owned provider. Do not schedule ongoing HarmonyOS maintenance, regression tests, SDK installation, device verification, or release gates. See platforms/harmonyos/SKILL.md.
- For desktop hot updates use `be kiri windows` and `be kiri linux`. Select the affected platform for an isolated change. Kiri acceptance is sufficient for release. Report GPU and device coverage separately. Reuse local images and remove only owned temporary outputs.
- Intel Mac is permanently unsupported. macOS builds, installers, updates, downloads and native verification target Apple Silicon arm64 only. Do not add macOS x86_64 or universal binaries. Keep Windows and Linux x64 support.
- Record compiler artifact sizes without a fixed 32 MiB release limit. Preserve integrity checks and unrelated input safety limits.
- Build Windows x64 releases on a native Windows x64 host; public releases include ZIP and MSI. Build macOS arm64 releases on Apple Silicon and produce a ZIP and DMG. Include install.ps1 and install.sh alongside the archives with SHA-256 checksums. Never claim another host's artifact as native validation.
- Before release, check version, complete file hashes, platform evidence, and CHANGELOG. build/ and dist/ are generated directories; keep .gitignore current.
- Commit, push, tag, or publish only when the user authorizes it. Review the full diff before push and record unverified scope and the assets actually published.
- Open docs/, editor/docs/, and platform test scripts only when the task needs them; do not load unrelated history for routine work.
