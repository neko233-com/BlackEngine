---
name: blackengine-macos
description: BlackEngine macOS 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。
---
# BlackEngine macOS 平台技能

- 运行时固定为 **hybrid AOT + wanglib 解释**：AppKit/Metal 宿主承载 AOT 桥，玩法由 `gameplay.wanglib` 解释加载。
- 当前正式导出入口尚未接线；模块元数据与技能先纳入统一注册表，后续宿主按 `wang-embed` 接入。
- 模拟器/构建主机验收与 iOS `.app` 区分；iOS 测试使用 `.app`，不使用 `.ipa`。
- 生命周期：`register -> load -> resolveSkill -> activate -> ready`，停用触发 `deactivate`。
- 项目覆盖：`platform-skills/macos/SKILL.md` 或 `platformSkillOverrides.macos`；模块开关：`platformModules.macos`。
- 触摸/指针输入：宿主接入时把 AppKit 指针/触摸事件统一喂入 `packages/touch-framework`；手势与摇杆状态机不在宿主侧重复实现。
- 共享基础库：统一使用引擎包 `packages/shared-core`（`BlackEngine-SharedCore`）的确定性 RNG、固定步长时钟、输入边沿、事件总线与存档信封；官方 19 个纯 Wang 基础库（定点/空间/寻路/噪声/序列化/压缩/文本/行为树/ECS/回放等）位于 `packages/`，宿主不重复实现。
