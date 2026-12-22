## 1. Desktop payload
- [x] 1.1 Check plan boundaries and native launcher on Windows, macOS and Linux plans.
- [x] 1.2 Stage a host-native Core editor, probe, demo and offline toolchain. Verify templates and failure paths.
- [x] 1.3 Connect Windows Full ZIP and MSI and verify file plans and XML without packaging.
- [ ] 1.4 Validate native Windows and Linux, signed distribution and installed upgrades on the relevant hosts.

## 2. Optional components
- [x] 2.1 Inspect native filenames for the model tools and WangFetch in a desktop plan.
- [x] 2.2 Reuse the source client's verified build slot in desktop staging and resolve the installed copy offline on macOS arm64.
- [ ] 2.3 Verify a complete signed first-run experience including model and download components on each delivery host.
- [x] 2.4 On macOS, inspect four linux-x64 plans for default Core, default Full, Core with both components enabled and Full with both disabled. Verify both shared GUID host scripts are listed each time.

## 3. Full readiness
- [x] 3.1 Record the [previous M4 baseline](../../../docs/desktop-distribution.md#上一版-m4-基线) from `tools/test-desktop-ready.ps1 -Context -Model <local-pmx>` with eight apps, isolated first run, local parallel fetch, offline reuse, model check and unchanged tree digest.
- [x] 3.2 Repeat [Full readiness on 2026-12-22](../../../docs/desktop-distribution.md#m4-桌面验收) with Wang 1.0.0 Release on macOS arm64. Compare the staged and source digests, resolve the private compiler despite invalid external overrides and recheck the installation after use.
- [x] 3.3 Confirm the staged downloader and [source client](../../../docs/plugin-downloader.md#如何复验) deduplicate three rows to two local packages, overlap requests and reuse them without new requests. Run the original fixture consumer in VM and native modes separately.
- [x] 3.4 Package the ownership-checked AgentCli in Full. On macOS arm64, check the 18-tool response, two-object Prefab batch, undo, redo, process isolation, missing entry and missing executable using an empty consumer PATH.
- [x] 3.5 Verify all 124 files after ZIP extraction. Compare Editor and AgentCli built from a clean source archive against the packaged binaries. Check the [measured scope](../../../docs/desktop-distribution.md#m4-桌面验收) before interpreting these results.
