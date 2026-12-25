# TapTap 小游戏导出

TapTap 小游戏是继[微信、抖音小游戏](mini-games.md)之后的第三条平行小游戏导出线，入口为 `tools/mini-game-taptap.ps1`，自检为 `tools/test-mini-game-taptap.ps1`，平台模块在 `platforms/taptap-minigame/`。启用时按 [可选 SDK 宏系统](sdk-macros.md) 使用 `SDK_TAPTAP`；未启用 `SDK_TAPTAP` 时 TapTap 适配器不暂存、不编译、不打包。

## 平台边界

- 与微信/抖音小游戏平行：独立导出目录、独立 `project.config.json` / `game.json` 等平台清单与独立入口配置，不覆盖微信/抖音产物，不修改其配置白名单。
- **共享后处理运行时**：直接复用 `minigame/runtime/post.js`，与微信/抖音共享 `assets/post.json` 消费与后处理通道；不要复制或分叉 `post.js`。变更 `post.js` 后仍须按 `docs/webgpu-web-validation.md#工程后处理` 复验两个既有平台与两个图集路径的 GPU 像素。
- **禁止 WebView 降级**：只使用小游戏宿主原生 Canvas 与 GPU 后端；宿主不支持所需后端时显式报错，不得退到 WebView、HTML 页面或浏览器加载器，也不得静默降级。
- **无凭据**：AppID 只是公开标识，不是令牌。工程源码、场景、`minigame.settings.json` 与导出包禁止写入 TapTap AppSecret、签名私钥、登录/支付密钥或测试账号；认证与凭据由宿主和发布流水线注入。线上热更只下发签名 WBC/元数据/资源，不下发 native slab、动态库或 JIT 映像。
- 导出只构建本机信任的 Wang 源码与受检资源；不登录、不上传、不提审。禁止把浏览器 WebGPU 或模拟宿主运行通过写成 TapTap 真机验证。

## 宿主与渲染

宿主 API 适配、生命周期与能力声明由 `platforms/taptap-minigame/` 模块提供；不得把微信 `wx` 或抖音 `tt` 的接口假设直接当成 TapTap 已支持能力。TapTap 小游戏与小游戏后端策略保持一致原则：首选宿主原生 GPU 能力，缺失时显式报错，不使用 WebGL 1 或 WebView 兜底。

后处理与图集路径沿用 `minigame/runtime/post.js` 与 `minigame/package.mjs` 的共享契约；导出包检查器按确定性顺序计算路径、长度与文件内容摘要，摘要用于防篡改比对，不是签名。

## 证据层级

1. **离线静态/单测**：`tools/test-mini-game-taptap.ps1`、`tools/test-sdk-macros.ps1`、`node --test minigame/tests/*.test.mjs`。
2. **模拟宿主与硬件读回**：导出包在受控模拟宿主与本机有 GPU 的浏览器中读回像素/后处理统计；这只证明包内 ABI 与共享 `post.js` 通道，不代表 TapTap 客户端。
3. **官方工具导入**：使用 TapTap 官方开发者工具导入刚导出的可信包，核对启动、触摸、横竖屏与控制台错误。
4. **真机验收**：在 TapTap 客户端真机检查首帧、输入、暂停恢复、音效、后处理与 `SDK_TAPTAP` 授权流程；未取得实机证据前，上述 1–3 层结果一律不得宣称"TapTap 真机已支持"。

无真机证据时报告写 `未验证`；缺官方工具或账号时写 `[blocked] 原因`。

## 验证

计划命令（尚未执行，结果未验）：

```powershell
pwsh -NoProfile -File ./tools/test-sdk-macros.ps1
pwsh -NoProfile -File ./tools/test-mini-game-taptap.ps1
pwsh -NoProfile -File ./tools/mini-game-taptap.ps1 -Project "$pwd/build/island"
node minigame/package.mjs --inspect <本次 TapTap 输出目录> taptap
node minigame/tests/verify-post.mjs <本次 results.json>
pwsh -NoProfile -File ./tools/test-mini-game.ps1
```

`<本次 TapTap 输出目录>` 与 `<本次 results.json>` 替换为本次 `tools/mini-game-taptap.ps1` 实际返回路径。`tools/test-mini-game.ps1` 作微信/抖音平行回归，确认共享 `post.js` 与既有导出未受影响。TapTap 官方工具导入与真机读回为独立后续项，当前**未验证**。
