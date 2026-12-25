## 1. Optional SDK macro registry

- [ ] 1.1 Implement `src/tools/SdkMacros.wang`: seven canonical macros, bitmask via remainder, `Validate`/`Decode`/`Encode`/`ValidateForPlatform`, platform table and `@Test` cases.
- [ ] 1.2 Implement `tools/sdk-macros.ps1`: resolve enabled macros from project/CLI, require optional `../wang/libraries` only when enabled, gate adapter staging/compilation/packaging, reject missing adapters and credentials.
- [ ] 1.3 Implement `tools/test-sdk-macros.ps1`: unknown/duplicate macro rejection, canonical roundtrip, platform compatibility, disabled adapter exclusion, credential scan.
- [ ] 1.4 Write `docs/sdk-macros.md` covering macro table, `SDK-MiniGame-WX` naming, `## 验证` planned commands and credential boundary.

## 2. TapTap mini-game export

- [ ] 2.1 Implement `platforms/taptap-minigame/` module metadata and skill, gated by `SDK_TAPTAP`, with explicit backend-unavailable error and no WebView fallback.
- [ ] 2.2 Implement `tools/mini-game-taptap.ps1`: export parallel to WeChat/Douyin, share `minigame/runtime/post.js`, reject credentials in source/package.
- [ ] 2.3 Implement `tools/test-mini-game-taptap.ps1`: package inspect, shared `post.js` byte match, disabled adapter exclusion, credential scan, WeChat/Douyin regression.
- [ ] 2.4 Write `docs/taptap-minigame.md` with evidence levels and `## 验证` planned commands.

## 3. 验证

计划命令（尚未执行，全部未勾选）：

- [ ] 3.1 `pwsh -NoProfile -File ./scripts/test-wang-resolver.ps1`
- [ ] 3.2 `pwsh -NoProfile -Command ". ./scripts/guard.ps1; $w = Get-Wang; Invoke-BeProcess $w @('test','src/tools/SdkMacros.wang','--strict','-j','1') 180; Invoke-BeProcess $w @('test','src/tools/SdkMacros.wang','--strict','-j','1','--native') 240"`
- [ ] 3.3 `pwsh -NoProfile -File ./tools/test-sdk-macros.ps1`
- [ ] 3.4 `pwsh -NoProfile -File ./tools/test-mini-game-taptap.ps1`
- [ ] 3.5 `pwsh -NoProfile -File ./tools/mini-game-taptap.ps1 -Project "$pwd/build/island"`
- [ ] 3.6 `node minigame/package.mjs --inspect <本次 TapTap 输出目录> taptap`
- [ ] 3.7 `node minigame/tests/verify-post.mjs <本次 results.json>`
- [ ] 3.8 `pwsh -NoProfile -File ./tools/test-mini-game.ps1`
- [ ] 3.9 `openspec validate sdk-macros-taptap --strict --no-interactive`

## 4. 真机与官方工具后续（未验证）

- [ ] 4.1 TapTap 官方开发者工具导入刚导出的可信包，检查启动、触摸、横竖屏与控制台错误。
- [ ] 4.2 TapTap 客户端真机首帧、后处理读回、暂停恢复、音效与 `SDK_TAPTAP` 授权流程。
- [ ] 4.3 各启用 SDK 的真实平台授权、登录回调与支付验证；未取得实机证据前不宣称支持。
