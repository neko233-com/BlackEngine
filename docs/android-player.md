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

## 签名演出与玩法更新

通过 `be player android -Project <项目> -PresentationUrl <HTTPS目录> -PresentationPublicKey <P256.der> -PresentationChannel main` 为正式 Player 启用独立的 `BEPRES1` 数据频道。玩家先验签，再校验 Timeline、Director 和后处理资源的长度及摘要。固定 tick 的玩法线程准备完整候选并原子保存凭证，Vulkan 使用同一帧内的镜头矩阵、调色和淡出参数。`confirm` 和 `back` 对应拾取和重置输入，分支事实 `score` 来自当前玩法。2D 使用原有精灵坐标，仍可使用字幕和后处理。[发布命令](project-signed-updates.md#演出资源频道)

`-SignedCodeUrl`、`-SignedCodePublicKey`、`-SignedCodeChannel` 和 `-SignedCodeMinimumEpoch` 配置 Ed25519 签名 WBC。代码提议在后台下载，在下一次非零玩法 tick 前交给受保护的 Wang Embed。构建时按 [统一版本记录](../editor/wang-release.json) 核对 SDK 与编译器。移动端设备验收单独记录。

`tools/android/test-presentation-feed.ps1 -Jdk <托管 JDK>` 使用真实发布器复验项目域、摘要和回滚保护。`tools/android/test-presentation-device.ps1 -BaseApk <Demo3D APK>` 在独立 BlueStacks 测试包验证两代 HTTPS 更新、离线恢复和 GPU 读回，临时证书只信任该测试包的回环连接。

Apple Silicon 上的 BlueStacks arm64 已完成这项验证。测试接收 HTTPS 的 v1 与 v2，在断开回环后恢复 v2，读回了原生 Vulkan 画面。屏幕截图为 720×1280。实体机、高刷实装和签名 WBC 激活仍待验收。

## 显示刷新与固定模拟

Android 11 及更新版本在 Surface 就绪时请求当前物理分辨率支持的最高刷新率。验证探针请求 60 Hz。Vulkan 按 `Choreographer` 和 FIFO 提交，并使用设备给出的实际可绘制尺寸。玩法独立累积每秒 60 个固定 tick。最终刷新率由 Android 根据设备、功耗和温控策略决定。 [Android 刷新率说明](https://developer.android.com/games/optimize/display-refresh-rate-change)

## 旧版设备记录

旧版在 Apple Silicon 的 BlueStacks Air（Android 16）安装 Demo3D。日志确认 WBC 会话和 OpenGL ES 3.2，完成 120 帧，实测绘制区域为 670×1112。Demo2D 的 WBC 在同版 Wang Embed 的无窗口探针中返回 68 项帧数据和 117 个精灵。APK 已核对两套 ABI、16 KiB ELF 对齐和签名。Windows 模拟器、AAB 分包安装和实体设备另验。

启用粒子的 Demo2D APK 也在同一环境跑过 120 帧。无窗口探针另验证了 48 个粒子的初始化、推进、绘制批次和状态摘要。
