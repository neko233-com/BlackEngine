# Android Player

`tools/player.ps1 android -Project <项目>` 默认使用原生 Android Activity、Vulkan 1.0 和 Wang Embed。最低 Android API 26。设备须支持 Vulkan。构建与运行均无需 WebView。APK 内置 Wang WBC 与 `arm64-v8a`、`x86_64` 两套 JNI 库。

NDK 的 `glslc` 和 `spirv-val` 在打包前编译并验证 SPIR-V。2D 选择 `sprite`，3D 选择 `player`，启用粒子或后处理时分别增加 `particle` 或 `post`。每个管线在 APK 的 `assets/` 或 AAB 的 `base/assets/` 下各有一个 `.vert.spv` 和一个 `.frag.spv`。项目启用粒子时，构建把引擎的 Wang 粒子入口放入 WBC。打包会核对暂存 WBC 的粒子入口和工程设置。

```powershell
pwsh -NoProfile -File ./tools/player.ps1 android -Project ./MyGame -OutDir ./build/android/MyGame
pwsh -NoProfile -File ./tools/player.ps1 android -Project ./MyGame -AppBundle
pwsh -NoProfile -File ./tools/player.ps1 android -Project ./MyGame -VerifyInstall -OutDir ./build/android/MyGame-verify
```

## 构建模块

源码版 Editor 与命令行共用打包入口。首次打包会准备 JDK 17、Android SDK、NDK、CMake 和 bundletool。构建使用引擎自己的 JDK 和 SDK。首次从同版 Wang 源码构建 Embed 时还需要 Rust。可从 Editor Console 或以下命令查看安装进度。机器文件保存在 `.env_local/android/toolchain/`。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 android plan
pwsh -NoProfile -File ./tools/be.ps1 android status
pwsh -NoProfile -File ./tools/be.ps1 android ensure
```

## 本机设备

验收只选真实可用的 MuMu 或 BlueStacks：Windows 自动优先已安装的 MuMu，找不到时选择已配置的 BlueStacks；macOS 使用 BlueStacks Air。不会查找 Android Studio Emulator、AVD 或 QEMU。

机器偏好保存在被 `.gitignore` 忽略的 `.env_local/android.json`。可选字段如下；不写密钥或凭据：

```json
{
  "schema": 1,
  "windows": { "provider": "auto", "manager": "C:/IDE/Netease/MuMu/nx_main/MuMuManager.exe", "instance": 0 },
  "macos": { "provider": "bluestacks" }
}
```

`provider` 可选 `auto`、`mumu` 或 `bluestacks`。Windows BlueStacks 需要在 `windows` 项提供 `blueStacksAdb`、`serial`，macOS 可用 `macos.adb`、`macos.sdk` 覆盖本机 Android SDK 路径。`tools/android/resolve-host.ps1` 只解析配置，不启动设备；`tools/android/test-host-resolver.ps1` 用虚拟路径检查选路。

## 签名与边界

默认使用 `.env_local/android/debug.keystore` 中的本地开发签名。发布时可传 `-Keystore` 和 `-KeyAlias`，按签名工具提示在本机输入密码。AAB 需要通过 bundletool 生成可安装的 APK。Windows MuMu 与 macOS BlueStacks 验收报告按设备分别记录。

普通 Android Player 执行随包 WBC。复验请使用一次性 applicationId 工程。验收命令为 `tools/android/test-native-package.ps1 -Apk <文件> -Package <applicationId>` 及上文的 `-VerifyInstall`。

验收时检查 logcat 中的 `Vulkan 1.0 renderer=` 及 120 帧记录。私有日志事件为 `VULKAN_READY`。旧版的设备测试结果仅供历史参考，当前 Vulkan 路径须单独验收。

## 旧版设备记录

旧版在 Apple Silicon 的 BlueStacks Air（Android 16）安装 Demo3D。日志确认 WBC 会话和 OpenGL ES 3.2，完成 120 帧，实测绘制区域为 670×1112。Demo2D 的 WBC 在同版 Wang Embed 的无窗口探针中返回 68 项帧数据和 117 个精灵。APK 已核对两套 ABI、16 KiB ELF 对齐和签名。Windows 模拟器、AAB 分包安装和实体设备另验。

启用粒子的 Demo2D APK 也在同一环境跑过 120 帧。无窗口探针另验证了 48 个粒子的初始化、推进、绘制批次和状态摘要。
