# Scoped gameplay Wasm cache

Wang 1.0.11, current selected BlackEngine 0.5.0, module requirement >=0.5.0.
Prepare only from the current exact compiler target receipt and separately
verified Web Embed SDK cache (tools/web-sdk.ps1). The gameplay VM and the
Embed SDK's wasm file are distinct release artifacts.

    pwsh -File tools/web-runtime.ps1 -Action Status -Root /absolute/private/cache -WangExe /absolute/wang
    pwsh -File tools/web-runtime.ps1 -Action Prepare -Root /absolute/private/cache -WangExe /absolute/wang
    pwsh -File tools/web-runtime.ps1 -Action Require -Root /absolute/private/cache -WangExe /absolute/wang

Require the SDK first. Status/Require never create the gameplay cache.
Prepare refuses ambient WANG_WASM_RUNTIME and an adjacent runtime sidecar,
uses a fresh fixed empty project with isolated home/temp/cwd, empty tool PATH,
CWANG=0 and a 20-second process deadline. The compiler and required host are
verified before use. Only its generated gameplay runtime matching the exact
published source witness can be atomically published. A damaged cache is
refused rather than silently replaced. Cache identity records the selected
compiler and Web SDK as well as the release Wasm input manifest; the latter
is not a generated project-bundle manifest.

The expected runtime is 4,487,423 bytes, SHA-256
e2054d313437742304709258f17067801d71bebea9d8f377515581f09e1b59f0.
The source is the published Wang commit 4491d07a67493b749f6df4d2ac8d5968e13a9c49.
No global release, editor, browser or device qualification is implied.

Actual official Mac ARM64 compiler/host proof: one fixed Wasm generation,
exact runtime bytes and SHA, status/require/cache reuse, seven refusal
controls (missing SDK/runtime, ambient/adjacent override, wrong identity,
damaged runtime require/prepare). Test-only verified fixture restoration
does not alter production refusal semantics. Receipt output SHA-256
33aacf85809c1a4a61133de1a942318ae15f8e760492f9d24a2ec8da0fce7fbc.
