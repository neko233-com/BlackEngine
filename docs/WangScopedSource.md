# BlackEngine 0.5.0 current scoped Wang source toolchain

Current selected engine release target: 0.5.0. Module compatibility declaration
uses blackengine-module/1 with minimum >=0.5.0 (not a claim that any future
engine or module has already been qualified). Exact selected engine and
module versions remain build/release evidence; ordinary dependency edges and
versions remain the actual Wang manifests and v3 locks. No old-source or
old-runtime fallback.

## Official scoped Wang 1.0.11 target inputs

The exact public Wang release ID 503819800, tag v1.0.11, commit
4491d07a67493b749f6df4d2ac8d5968e13a9c49,
tree aba8acaa1ce650a5173fcc442d4eef744216a291, has individually published
compiler targets Mac ARM64 and Linux x64, and independently published
Web Embed SDK (ABI 2, scratch 1, Node-run synthetic replay, not physical
browser/device). The global Latest/current full bundle was not substituted.
Both target receipts and scoped SDK receipt explicitly global_complete=false.

- Mac actual compiler + required libwang_host.dylib exact bytes verified.
- Linux x64 official static sole compiler payload verified from its exact
  public receipt/checksum; not an extra Linux run by this engine.
- Both compiler targets carry exactly the same qualified gameplay Wasm
  identity SHA-256 e2054d313437742304709258f17067801d71bebea9d8f377515581f09e1b59f0.
- Web SDK exact separate ZIP SHA-256
  71f76b529febf01092276586c814b6ac6d78ac1125ced519d2f72b43882d57cf.
  Its own embed Wasm, ABI headers, license and manifest are not the gameplay
  Wasm; the latter comes from the exact selected compiler and must match
  the published scope. Web SDK receipt
  0ac1d9bbbc1d6c7becba577b1a7e7b62373c593b0cdfa9cff9aa434975f181da.
- Windows native compiler/Embed SDK, Linux ARM64 compiler, Android and iOS
  current-source player modules are not represented until actually qualified
  and published. No use of historical 1.0.10 artifacts in current source.
  Historical complete editor/wang-release.json and platforms/runtime.lock.json
  are retained byte-for-byte, not relabelled. Current full packaging requires
  exact selected engine version and current Wang source plus all independently
  verified needed runtime/SDK inputs.

## Actual scope and qualification

Current source resolver uses the scoped compiler metadata, exact selected
target receipts + checksum rows, actual digest before compiler invocation,
and explicit version check. Candidate source preview may select exact 1.0.11
for development; Full release requires engine version 0.5.0, exact current
Wang tag/commit and independently validated full runtime/module lock.
Unsupported platform or old compiler/hash cannot silently fall back.
Pure compatibility parser supports exact/minimum/comparison intersections,
caret and tilde with stable canonical versions (no prerelease and no
component beyond UInt64, no signed/float conversion), maximum eight terms.

Actual official Apple ARM64 compiler SHA-256
da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b:
strict ownership diagnostics 0; focused tests VM/WBC/native 4/4 each.
Final exact key controls reject a malformed compiler target set and a
malformed Web SDK file-key alias. Current minimum-only declaration is
>=0.5.0. The test graph is isolated from the not-yet-migrated engine root.
Actual source GetWang(false) explicit verified official compiler+host+version.
The PowerShell entry points and editor consumers require their separate
coherent migration and are not changed by this source checkpoint.
No full editor/engine, mobile/device, installed application or release
qualification is inferred.

## Exact input and source identities

- editor/wang-compiler-targets.json: 3a9b9ce0ec9bbf3588734a2106acb772c733638958625a4e29404012d196d04f
- editor/wang-platform-targets.json: 85e6ec4d6020e1114c64434c337a872a5897d5b968dd5b025102c4455e828ea5
- tools/source/WangTargets.wang: c8587bd1e8c4bb35cc73f36fead6670a467d348e7366bf77c5ce7fab926703d5
- tools/source/Host.wang: 7ff6be4b7eaabbedb350f4a44730fa80f60b2386614685516925b84d15c38b05
- tools/source/ScopedWangTargets.test.wang: 30c6fb4865db39c28e9b2c1b49e04b8951ce16a026800da611edd0112f9b768b
- editor/wang-target-receipts/SHA256SUMS-aarch64-apple-darwin: 7517d27e6877ff6f83470bca938e73c0626d3047f8d1c56d5ef6ae46758dfe4f
- editor/wang-target-receipts/SHA256SUMS-web-embed-sdk: 6d2b802f99819ffa099ca93a4a845d74a94e94894a4b339c268fb570ca67b4fd
- editor/wang-target-receipts/SHA256SUMS-x86_64-unknown-linux-musl: 5af52086ebf5c60a923298078820d21003ed53b6e7f9ba27d6df5e00d1e5a46e
- editor/wang-target-receipts/wang-release-target-aarch64-apple-darwin.json: 7515e74d6a7ef41d7eb8e1fe5eaf632147aa6381407702826cabdab5a163d860
- editor/wang-target-receipts/wang-release-target-x86_64-unknown-linux-musl.json: 98ad7b7eaa2cd6e70fa481e835e9ff994801228ca228cb9ed1c8cfa583d88651
- editor/wang-target-receipts/wang-release-web-embed-sdk.json: 0ac1d9bbbc1d6c7becba577b1a7e7b62373c593b0cdfa9cff9aa434975f181da

Actual retained focused evidence SHA-256:

- key-check.out: 176a1696df7c5fe5b5ec22ba0ea8315582784d06eb0b09868dd56e0e322c69cd
- key-vm.out: 39793947e13d49e26e5102443555e5c1d191e556fe8e5695f5748bb539fc9cd0
- key-wbc.out: 0fb40ded9e86838ef6786d7e48b6bed377983edc243e2f6e6aaf435d72a89946
- key-native.out: 5b7b41fc21284abf4c57be213579b48a98daf81f8207e341fe7ad65487e30100
