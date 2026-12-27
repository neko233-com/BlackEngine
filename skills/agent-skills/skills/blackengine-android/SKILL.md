---
name: blackengine-android
description: BlackEngine Android 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。
---
# BlackEngine Android 平台技能

- Android API 26 起使用原生 Vulkan 1.0。JNI 宿主通过 `wang-embed` 加载 `gameplay.wanglib`，无需 WebView。
- 用 `tools/player.ps1 android -Project <dir>` 导出 APK，追加 `-AppBundle` 导出 AAB。NDK 在构建时编译并验证 SPIR-V，按项目开关包含粒子和后处理。
- 触摸、生命周期日志、AAB/APK 打包沿用平台模块能力声明。
- 生命周期：`register -> load -> resolveSkill -> activate -> ready`，停用触发 `deactivate`。
- 项目覆盖：`platform-skills/android/SKILL.md` 或 `platformSkillOverrides.android`；模块开关：`platformModules.android`。
- 触摸输入：`MotionEvent` 触点坐标与 `eventTime` 统一喂入 `packages/touch-framework`；手势与摇杆状态机不在 Kotlin/JNI 侧重复实现。
