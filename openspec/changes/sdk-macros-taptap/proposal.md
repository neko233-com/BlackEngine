## Why

BlackEngine needs opt-in third-party platform SDKs without forcing official libraries into the core engine or staging unused adapters into builds. TapTap mini-game export also needs a first-class path parallel to WeChat and Douyin instead of ad-hoc platform branches.

## What Changes

- Add `src/tools/SdkMacros.wang` (engine core registry) plus `tools/sdk-repos.json` / `tools/sdk-repos.ps1` (Unity-UPM-style sibling Git package registry; explicit `be sdk ensure` clone, no implicit download): canonical eight-macro bitmask registry (`SDK_ALIPAY`, `SDK_GOOGLE_PLAY`, `SDK_IOS`, `SDK_MINIGAME_WX`, `SDK_PHONE_LOGIN`, `SDK_TAPTAP`, `SDK_TEAMVOICE`, `SDK_TENCENT`), validation, encoding/decoding and platform compatibility; maps the official WeChat mini-game SDK package `SDK-MiniGame-WX` to `SDK_MINIGAME_WX` and gates the AOT `BlackEngine-TeamVoice` core via `SDK_TEAMVOICE`.
- Add `tools/sdk-macros.ps1` and `tools/test-sdk-macros.ps1` to resolve enabled macros per project, require optional libraries from `../wang/libraries` only when enabled, and guarantee disabled adapters are not staged, compiled or packaged.
- Add `platforms/taptap-minigame/`, `tools/mini-game-taptap.ps1` and `tools/test-mini-game-taptap.ps1`: TapTap mini-game export parallel to WeChat/Douyin, gated by `SDK_TAPTAP`, sharing `minigame/runtime/post.js`, with explicit errors instead of WebView fallback.
- Add `docs/sdk-macros.md` and `docs/taptap-minigame.md` with credential boundaries, evidence levels and planned verification commands.

## Capabilities

### New Capabilities

- `sdk-macros`: optional compile-time SDK feature-gating macros, canonical validation and adapter staging boundary.
- `taptap-minigame`: TapTap mini-game export parallel to WeChat/Douyin with shared post-processing runtime and no WebView fallback.

## Impact

Core engine runtime, interface signatures, WeChat and Douyin exports remain unchanged. No credentials enter project files or exports. Real-device TapTap and third-party SDK authorization are hardware/account dependent and stay unverified until separate acceptance.
