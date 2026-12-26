---
name: blackengine-web
description: BlackEngine Web 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。
---
# BlackEngine Web 平台技能

- 渲染：WebGPU 优先、WebGL2 回退；通过 `canvas.dataset.graphics` 与状态接口读取实际后端，不伪装结果。
- 导出：`tools/player.ps1 web -Project <dir>` / `tools/pack-web.ps1`。
- GPU 项目的 `src/gameplay.wang` 编译进 `gameplay.wasm`，使用 Wang Wasm C ABI v2。每个 WebAssembly 实例只装载一次 bundle，之后逐帧调用 `wang_run_loaded`；同一 VM 中的 Wang 全局状态跨帧保留。关闭时调用 `wang_unload`，更换 bundle 会重置项目状态。
- 旧的一次性 `wang_run_bundle` 每次都冷加载，不能用于逐帧游戏循环。宿主应在启动时检查 ABI 版本，不匹配时明确失败。
- Android Player 复用同一份 Web 构建，把 HTML、JS、WASM 和场景资源离线打包进本地 WebView；Android 打包与验收见 `blackengine-android`。
- 生命周期：`register -> load -> resolveSkill -> activate -> ready`，停用触发 `deactivate`。
- 项目覆盖：`platform-skills/web/SKILL.md` 或 `platformSkillOverrides.web`；模块开关：`platformModules.web`。
- 触摸/指针输入：浏览器 Pointer Events 统一喂入 `packages/touch-framework`；手势与摇杆状态机不在 JS 宿主侧重复实现。
