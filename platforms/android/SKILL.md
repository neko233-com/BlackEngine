---
name: blackengine-android
description: BlackEngine Android 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。
---
# BlackEngine Android 平台技能

- GPU 项目的 Android Player 复用 Web 构建，通过本地 Android WebView 运行 WebGPU（有适配器时）或 WebGL2。HTML、JS、WASM、场景、纹理与音频资源都在 APK 内；该运行时不申请 `INTERNET` 权限。
- 导出：`tools/player.ps1 android -Project <dir>` 生成离线 APK；目前使用本地调试签名，尚不支持自定义发布 keystore 和 AAB。
- Wang gameplay 使用 Wasm C ABI v2：bundle 在实例中装载一次，逐帧调用时复用 VM 状态；一次性 `wang_run_bundle` 不适合作为游戏帧入口。
- macOS 上传入 `-VerifyInstall` 会安装到 BlueStacks Air，检查 APK 内 WebView 资源与网络权限、首帧绘制和进程存活，并保存屏幕截图和 JSON 报告。配置 `hud: "player-position"` 时还会验证 Android Back 暂停与点按恢复；无此 HUD 时报告会注明未测 pause/resume，Back 保持默认关闭 Activity 行为。此检查不代表完整玩法交互矩阵。
- 生命周期：`register -> load -> resolveSkill -> activate -> ready`，停用触发 `deactivate`。
- 项目覆盖：`platform-skills/android/SKILL.md` 或 `platformSkillOverrides.android`；模块开关：`platformModules.android`。
- 键鼠、触控和手柄输入由共享 Web Player 接入；不要额外写一套 Android 专属游戏模拟时钟。
