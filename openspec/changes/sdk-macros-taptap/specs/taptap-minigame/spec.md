## ADDED Requirements

### Requirement: TapTap mini-game export parallel to WeChat and Douyin

`tools/mini-game-taptap.ps1` and `platforms/taptap-minigame/` SHALL provide a TapTap mini-game export parallel to the WeChat and Douyin export lanes, gated by `SDK_TAPTAP`, writing to its own output directory without overwriting or altering existing mini-game outputs.

#### Scenario: Parallel export and gate

- **WHEN** `tools/mini-game-taptap.ps1` exports a trusted demo2d gameplay project with `SDK_TAPTAP` enabled
- **THEN** the output passes `minigame/package.mjs --inspect <output> taptap`, contains the TapTap adapter and no disabled adapters, and WeChat/Douyin exports remain unchanged

### Requirement: Shared post-processing runtime without fork

The TapTap export SHALL reuse `minigame/runtime/post.js` as the single shared post-processing implementation and SHALL NOT duplicate or fork it.

#### Scenario: Shared post.js verification

- **WHEN** `tools/test-mini-game-taptap.ps1` and `node minigame/tests/verify-post.mjs <results.json>` run on a TapTap export
- **THEN** the exported `post.js` matches the shared runtime byte-for-byte and post-processing draws are recorded consistently with the shared contract

### Requirement: Explicit GPU failure, no WebView fallback

TapTap mini-game SHALL render on the host native Canvas/GPU path and SHALL fail explicitly when the required backend is unavailable; it SHALL NOT fall back to WebView, HTML pages or a browser loader, nor claim WebGL 1 support.

#### Scenario: Unsupported host backend

- **WHEN** the TapTap host lacks the required GPU backend
- **THEN** export or runtime reports an explicit backend-unavailable error and no WebView/HTML fallback artifact is produced

### Requirement: No credentials and no unverified device claims

TapTap export SHALL NOT embed credentials in project files or packages, and documentation/test reports SHALL NOT claim TapTap real-device or official-tool results without corresponding executed evidence.

#### Scenario: Credential and evidence boundary

- **WHEN** `tools/test-mini-game-taptap.ps1` inspects a TapTap export and reports results
- **THEN** no secret/token/private key is present, and official-tool import and real-device readback remain marked `未验证` until separately run
