---
name: blackengine-douyin-minigame
description: BlackEngine 抖音小游戏平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。
---
# BlackEngine 抖音小游戏平台技能

- 运行时固定为 **hybrid AOT + wanglib 解释**；不保留旧 C++ emitter 路径。
- 抖音默认要求 WebGPU 渲染、竖屏 `portrait`，触摸输入映射到玩法按键。
- 生命周期：`register -> load -> resolveSkill -> activate -> ready`，停用触发 `deactivate`。
- 项目覆盖：`platform-skills/douyin-minigame/SKILL.md` 或 `platformSkillOverrides.douyin-minigame`。
- 开关：`platformModules` 中 `douyin` / `douyinMiniGame` 为 `true`；缺省导出该平台时默认启用。
- 触摸输入：`tt.onTouchStart/Move/End/Cancel` 统一喂入 `packages/touch-framework`（左上原点 + 毫秒时间戳）；不在小游戏宿主侧重复实现手势状态机。
- 共享基础库：统一使用引擎包 `packages/shared-core`（`BlackEngine-SharedCore`）的确定性 RNG、固定步长时钟、输入边沿、事件总线与存档信封；官方 19 个纯 Wang 基础库（定点/空间/寻路/噪声/序列化/压缩/文本/行为树/ECS/回放等）位于 `packages/`，宿主不重复实现。
