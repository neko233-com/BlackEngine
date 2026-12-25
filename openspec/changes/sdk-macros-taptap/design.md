## Decisions

- **Canonical bitmask without bitwise ops**: `Macros.wang` sorts the seven macro names ordinally, assigns bit `i` value `2^i` (`FullMask() = 127`), and implements `Has` with `mask % (bit * 2) >= bit`. Wang has no bitwise operators; remainder arithmetic gives identical results on interpreter and native AOT. State is passed explicitly through parameters; no top-level `var` globals.
- **Fixed platform table**: platforms are `android`, `app`, `douyin`, `ios`, `macos`, `taptap`, `wechat`, `windows`; mini-game platforms are `wechat`, `douyin`, `taptap`. Bit values never depend on platform, so `SDK_TAPTAP` has mask `32` for both `app` and `taptap`. `ValidateForPlatform` rejects incompatible macros explicitly.
- **Naming split**: feature macro `SDK_MINIGAME_WX` corresponds to the official WeChat mini-game SDK package `SDK-MiniGame-WX` (hyphenated). Documentation and tooling keep the distinction; unknown hyphenated macro names are rejected.
- **Opt-in dependency resolution**: all macros default off (`mask = 0`, canonical `""`). Optional official libraries come from the current Wang Release sibling `../wang/libraries` only for enabled macros; the compiler is resolved with the standard current-Release resolver, never PATH/debug/historical fallbacks.
- **Staging gate**: `tools/sdk-macros.ps1` derives the enabled adapter set from the canonical mask. Disabled adapters are absent from the staged tree, compilation inputs and export package; an enabled macro with a missing adapter or official library is a hard error with no silent fallback.
- **Credential exclusion**: AppID/applicationId are public identifiers, not tokens. Secrets, keys and credentials are never staged into project files or exports; runtime/authorization injection is the host and release pipeline's responsibility. Remote distribution carries only signed WBC/metadata/assets.
- **TapTap parallel lane**: `tools/mini-game-taptap.ps1` and `platforms/taptap-minigame/` mirror the WeChat/Douyin export structure without overwriting their outputs, reuse `minigame/runtime/post.js` verbatim from the shared runtime, and gate TapTap adapter inclusion on `SDK_TAPTAP`. Missing host GPU capability is an explicit error; WebView and HTML fallbacks are forbidden.

## Risks / Trade-offs

- Adapter staging checks depend on parallel implementation lanes landing `tools/sdk-macros.ps1`, `tools/test-sdk-macros.ps1`, `platforms/taptap-minigame/`, `tools/mini-game-taptap.ps1` and `tools/test-mini-game-taptap.ps1`; until then documented commands are planned, not executed.
- TapTap host API behavior, official developer-tool import and real-device GPU/post-processing readback cannot be proven offline. Test results from simulated hosts or browsers are explicitly not device claims.
