---
name: blackengine-wechat-minigame
description: BlackEngine 微信小游戏平台模块内置技能；平台模块激活时自动加载，可被项目 platform-skills/wechat-minigame/SKILL.md 覆盖。
---
# BlackEngine 微信小游戏平台技能

- 运行时固定为 **hybrid AOT + wanglib 解释**：宿主用 AOT/embed 桥接，玩法逻辑打成 `gameplay.wanglib`，不生成 C++ 源码。
- 导出目标：`wechat`（竖屏、Canvas 2D/WebGL、触摸映射、左上 `lang` 热区）。
- 模块激活生命周期：`register -> load -> resolveSkill -> activate -> ready`；停用触发 `deactivate`。
- 覆盖内置技能：在项目创建 `platform-skills/wechat-minigame/SKILL.md`，或在 `blackengine.project.json` 的 `platformSkillOverrides.wechat-minigame` 指定项目内路径。
- 模块开关：`platformModules: { "wechat": true }`（也支持数组或 `wechatMiniGame` 别名）；显式 `false` 时不激活。
- 导出验收以 `platform-modules.json` 与包内 `platform-skills/wechat-minigame/SKILL.md` 为准；宿主与 IDE 真机验证需另跑。
- 触摸输入：`wx.onTouchStart/Move/End/Cancel` 统一喂入 `packages/touch-framework`（左上原点 + 毫秒时间戳）；不在小游戏宿主侧重复实现手势状态机。
- 共享基础库：统一使用引擎包 `packages/shared-core`（`BlackEngine-SharedCore`）的确定性 RNG、固定步长时钟、输入边沿、事件总线与存档信封；官方 19 个纯 Wang 基础库（定点/空间/寻路/噪声/序列化/压缩/文本/行为树/ECS/回放等）位于 `packages/`，宿主不重复实现。
