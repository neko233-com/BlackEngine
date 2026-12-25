## ADDED Requirements

### Requirement: Canonical optional SDK macro registry

`src/tools/SdkMacros.wang` SHALL define exactly eight opt-in macros in canonical ordinal order — `SDK_ALIPAY` (1), `SDK_GOOGLE_PLAY` (2), `SDK_IOS` (4), `SDK_MINIGAME_WX` (8), `SDK_PHONE_LOGIN` (16), `SDK_TAPTAP` (32), `SDK_TEAMVOICE` (64), `SDK_TENCENT` (128) — with `FullMask() = 255`, deterministic validation, encoding/decoding and bit tests without bitwise operators.

#### Scenario: Canonical mask and roundtrip

- **WHEN** `Macros.wang` tests run on interpreter and native AOT
- **THEN** `MacroCount() = 8`, `FullMask() = 255`, `Validate` rejects unknown and duplicate macros, `Encode(Decode(text))` equals canonical comma-separated order, and `Has` matches `(mask % (bit * 2)) >= bit` for all eight macros including invalid masks

### Requirement: WeChat mini-game SDK naming

The WeChat mini-game SDK package SHALL be named `SDK-MiniGame-WX` in official package references and mapped to the feature macro `SDK_MINIGAME_WX`; hyphenated names SHALL NOT appear in the macro mask.

#### Scenario: Macro name vs package name

- **WHEN** `SDK_MINIGAME_WX` is validated and `SDK-MiniGame-WX` is passed to `Validate`
- **THEN** the underscored macro is accepted as a known bit-8 macro and the hyphenated package name is rejected as `unknown_macro:SDK-MiniGame-WX`

### Requirement: Platform compatibility with stable bit values

`ValidateForPlatform` SHALL reject macros on incompatible platforms with `incompatible_platform:<macro>:<platform>`, keep bit values platform-independent, and recognize `android`, `app`, `douyin`, `ios`, `macos`, `taptap`, `wechat`, `windows` with `wechat`, `douyin`, `taptap` as mini-game platforms.

#### Scenario: Cross-platform macro mask

- **WHEN** `SDK_TAPTAP` is validated for `app` and `taptap`, and `SDK_MINIGAME_WX` for `ios`
- **THEN** both `SDK_TAPTAP` validations return mask `32`, and `SDK_MINIGAME_WX` on `ios` returns `incompatible_platform:SDK_MINIGAME_WX:ios`

### Requirement: Optional official libraries and disabled adapter exclusion

`tools/sdk-macros.ps1` SHALL resolve optional official libraries from the current Wang Release `../wang/libraries` only for enabled macros and SHALL NOT stage, compile or package adapters for disabled macros; an enabled macro missing its adapter or official library SHALL fail explicitly.

#### Scenario: Disabled and enabled adapters

- **WHEN** `tools/test-sdk-macros.ps1` builds with an empty macro set and with a single enabled `SDK_TAPTAP`
- **THEN** the empty build stages/compiles/packages no SDK adapters, the `SDK_TAPTAP` build stages only the TapTap adapter, and a missing required adapter produces a non-zero explicit error without silent fallback

### Requirement: No credentials in project or export

Neither project configuration, source, scene data nor any export SHALL contain SDK secrets, private keys, tokens or test credentials; AppID/applicationId SHALL be treated only as a public identifier.

#### Scenario: Credential scan

- **WHEN** `tools/test-sdk-macros.ps1` inspects staged project files and export output
- **THEN** no credential fields or secret values are present and any detected credential fails the build
