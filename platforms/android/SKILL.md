---
name: blackengine-android
description: BlackEngine Android 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。
---
# BlackEngine Android 平台技能

- 运行时固定为 **hybrid AOT + wanglib 解释**：JNI/GLES 宿主通过 `wang-embed` 加载 `gameplay.wanglib`，不再生成 C++ AOT 源码。
- 导出：`tools/player.ps1 android -Project <dir>`；当前旧宿主待迁移到 `wang-embed`，迁移前入口显式报 retired。
- 触摸、生命周期日志、AAB/APK 打包沿用平台模块能力声明。
- 生命周期：`register -> load -> resolveSkill -> activate -> ready`，停用触发 `deactivate`。
- 项目覆盖：`platform-skills/android/SKILL.md` 或 `platformSkillOverrides.android`；模块开关：`platformModules.android`。
- 触摸输入：`MotionEvent` 触点坐标与 `eventTime` 统一喂入 `packages/touch-framework`；手势与摇杆状态机不在 Kotlin/JNI 侧重复实现。
- 共享基础库：统一使用引擎包 `packages/shared-core`（`BlackEngine-SharedCore`）的确定性 RNG、固定步长时钟、输入边沿、事件总线与存档信封；官方 19 个纯 Wang 基础库（定点/空间/寻路/噪声/序列化/压缩/文本/行为树/ECS/回放等）位于 `packages/`，宿主不重复实现。
