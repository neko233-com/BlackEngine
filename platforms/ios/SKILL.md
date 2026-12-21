---
name: blackengine-ios
description: BlackEngine iOS 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。
---
# BlackEngine iOS 平台技能

- 运行时固定为 **hybrid AOT + wanglib 解释**：Swift/Metal 宿主通过 `wang-embed` 加载 `gameplay.wanglib`，AOT 只承载引擎/宿主桥。
- 导出：`tools/player.ps1 ios -Project <dir>` → `BlackEngine-iOS.zip`；模拟器测试使用 `tools/ios/build-sim.ps1` 生成的 **`.app`**，不是 `.ipa`。
- Metal 渲染、CoreText HUD、GameController、安全区通过 `gameplay.layout` / `gameplay.texts()` 接入。
- 生命周期：`register -> load -> resolveSkill -> activate -> ready`，停用触发 `deactivate`。
- 项目覆盖：`platform-skills/ios/SKILL.md` 或 `platformSkillOverrides.ios`；模块开关：`platformModules.ios`。
- 触摸输入：UIKit `touchesBegan/Moved/Ended/Cancelled` 统一喂入 `packages/touch-framework`（`UITouch.location(in:)` 已是左上原点，时间戳转毫秒）；手势与摇杆状态机不在 Swift 侧重复实现。
- 共享基础库：统一使用引擎包 `packages/shared-core`（`BlackEngine-SharedCore`）的确定性 RNG、固定步长时钟、输入边沿、事件总线与存档信封；官方 19 个纯 Wang 基础库（定点/空间/寻路/噪声/序列化/压缩/文本/行为树/ECS/回放等）位于 `packages/`，宿主不重复实现。
