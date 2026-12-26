---
name: blackengine-taptap-minigame
description: BlackEngine TapTap 小游戏平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。 / Built-in TapTap mini-game platform skill.
---
# BlackEngine TapTap 小游戏平台技能 / TapTap Mini Game Skill

- 运行时固定为 **hybrid AOT + wanglib 解释**；玩法逻辑打成 `gameplay.js`（wang-embed WebAssembly + BEWANG-BUNDLE/1），不生成 C++ 源码、不加载动态库或 JIT 映像。
- 导出入口是独立可信入口 `tools/mini-game-taptap.ps1`：只生成新的本地导出目录，不上传、不调用 IDE 钩子、不允许 WebView/HTML 降级、不写入用户工程。
- 图形优先级：**宿主原生 Metal -> WebGPU -> WebGL2**，仅在宿主提供时选择；显式请求宿主不支持的后端必须报错，禁止静默降级。共享 `minigame/runtime/post.js` 及运行时文件按字节复制，不分叉。
- 生命周期：`register -> load -> resolveSkill -> activate -> ready`；停用触发 `deactivate`。
- 模块开关：`platformModules` 中 `taptap` / `taptapMiniGame` / `taptap-minigame` 为 `true`（也支持数组或别名）；显式 `false` 时不激活。
- 项目覆盖：`platform-skills/taptap-minigame/SKILL.md` 或 `blackengine.project.json` 的 `platformSkillOverrides.taptap-minigame`。
- 输入：`tt` 画布触摸事件按左上原点 + 毫秒时间戳统一喂入 `packages/touch-framework`；不在宿主侧重复实现手势状态机。
- SDK 宏门控：遵循 BlackEngine 的可选 SDK 宏系统（`docs/sdk-macros.md`），`-Macros` 仅允许 `SDK_TAPTAP`（位值 32），其他平台宏显式报 `incompatible_platform`，未知/重复宏报 `unknown_macro` / `duplicate_macro`；由 `tools/sdk-macros.ps1 -Platform taptap` 只暂存启用的适配器，禁用适配器不进导出包。宏只声明能力，不写入凭据、令牌或加载逻辑。
- 验收证据：导出清单 `taptap.manifest.json`、导出证据 `evidence/export.json` 与模拟宿主证据 `evidence/simulated-host.json` 分开记录；模拟宿主不是真机，`deviceVerified` 恒为 `false`，真机与官方工具验证需另行完成。
