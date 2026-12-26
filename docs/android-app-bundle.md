# Android App Bundle：历史原生发布与分包验收

> 此文记录之前的原生 GLES APK/AAB 构建链，不适用于当前 `tools/player.ps1 android` 入口。当前入口仅生成本机调试签名的离线 WebView APK；详见 [Android WebView Player](android-webview-player.md)。

`-AppBundle` 选择 Android 产物类型。默认仍为独立 APK。它与 [BE4 资源更新](android-player.md) 的 `-Bundle` 是两个开关，可同时使用。AAB 不直接安装，不能把成功导出当成运行证明。

## 从项目导出

依赖见 [Android 工具链](android-player.md)。额外需要支持 16 KiB 配置的 [bundletool](https://developer.android.com/tools/bundletool)。解析顺序：`-Bundletool <本机可信的 jar 路径>`、`BUNDLETOOL_JAR`、已装 Unity Hub Editor 的 AndroidPlayer/Tools。构建不联网下载；明确指定的路径无效则失败。Windows 本机测试组合为 JDK 17、Build Tools 36.0.0、bundletool 1.17.2。jar 是可执行构建工具，不要采用未经确认的项目附件。

```powershell
$env:WANG_EXE=(Resolve-Path ../wang/target/release/wang.exe).Path
$p='build/garden-v2' # 或 build/islands
pwsh -NoProfile -File tools/player.ps1 android -Project $p -AppBundle
```

输出 `dist/projects/<applicationId>/android/blackengine-game.aab`，不改同目录 APK。显式 `-OutDir` 优先。输出的 SIGNER_SHA256 是签名证书指纹，SHA256 是文件摘要。默认沿用本机开发证书，**不可当成生产上传密钥**。正式签名必须在用户自己的交互终端同时指定 `-Keystore`、`-KeyAlias`，由 JDK jarsigner 提示输入，不将密码作为脚本参数。签名失败不切回开发签名。不上传、不创建商店条目，不检查商店账号与版本号历史。

- 游戏逻辑由 Wang 编译为原生 x86_64 与 arm64-v8a 库；同一次构建的 DEX、5 档图标、身份文件、着色器与游戏资源逐项比对。临时 raw.apk 是未签名的中间文件，不是复用 dist 的旧 APK。AAPT2 用同一清单与已编译资源生成 protobuf，bundletool 生成单 base 模块。JDK 工具只在构建机执行，不编入 Android 宿主。
- 检查签名覆盖和证书有效期、ELF64 机器类型与 PT_LOAD 对齐、[16 KiB 原生库分包设置](https://developer.android.com/guide/practices/page-sizes)、包名、版本和 Activity。成功后再从同目录临时文件替换目标。检查器仅用于本机受信项目，单项上限 128 MiB，内容合计上限 512 MiB，并非任意第三方归档沙箱。
- 资源更新沿用项目 ID 隔离、HTTPS 与 P-256 公钥；应用上传签名和内容签名互不替代。使用 `-AppBundle -Bundle -UpdateUrl <HTTPS目录> -PublicKey <SPKI文件>`，不能加离线开发源、帧计时探针或 APK 专用的 `-VerifyInstall`。
- 如需核验已构建的整套产物，使用下列命令。要求默认路径下已有 MSI、APK、AAB、Web 与 Apple 源码。附加 `-SignerSha256` 时指纹应来自独立可信记录；不传仅检查签名一致性，不证明发布者是谁。

```powershell
pwsh -NoProfile -File tools/verify-project-build.ps1 -Project $p -AppBundle
pwsh -NoProfile -File tools/verify-project-build.ps1 -Project $p -AppBundle -Installed -MuMu
```

`-Installed` 检查当前 Windows 安装；这里 `-MuMu` 启动的是已安装的**独立 APK**，不是临时分包。六份资源核对指 Windows 构建目录 EXE、已安装 EXE、APK、AAB、Web、Apple 源码，不能据此认定 iOS 真机通过或各平台已编入同一版玩法代码。

## 实际分包安装

```powershell
pwsh -NoProfile -File tools/android/test-bundle-export.ps1
pwsh -NoProfile -File tools/android/test-app-bundle.ps1 -MuMu -Instance 0
```

第一条在独立目录构建普通 APK、带 BE4 配置的 AAB，验证既有文件未被误改。测试公钥与无效域名只检查是否编入 DEX，不发请求。拒绝非法参数、篡改内容、额外未签名条目、缺少原生库或已签名资源。

第二条要求已启动的 MuMu x86_64，默认工程为 build/garden-v2 和 build/islands，仅运行可信的原版玩法。测试复制源码和资产到新工程并生成随机应用 ID，不复制原产品身份或安装缓存。每一轮读取本机模拟器设备描述，生成匹配的 APK 集；另用合成的 ARM64 描述做静态检查。中间文件 unsigned.apks 未签名提示是预期的：测试用一次性本机证书重新签署拆出的 APK，签名前后均检查 zipalign，签名后执行 apksigner verify。比对分包与 AAB 内的 DEX、着色器、图标、游戏资产和目标 ABI 原生库。只给明确的 MuMu 实例安装基础包和适用的配置包，拒绝已有 ID。每次按设备实际安装路径核对所有文件摘要，检查 GPU 回读、输入移动、音频播放头和截图，再用已改动的本地分包做拒绝测试。结束时卸载本轮临时 ID。不改变现有样例的安装。

在 build/android-aab/<会话>/<demo2d 或 demo3d>/ 先看 summary.json，详细证据见 report.json、mumu.png、build.log、arm64-static/。**边界**：本地开发签名与临时拆包签名不等于 Play 分发签名，未验证 Play 商店上传、审核、真机 ARM64/16 KiB 内核或正式 HTTPS 热更源。

## 2026-12-12 本机记录

- 原项目开发签名 AAB：garden 1.0.1(2) 1,313,840 字节；islands 1.0.0(1) 1,246,770 字节。build/aab-verified-garden-v2.json、build/aab-verified-islands.json 中各有六份相同的烘焙场景、纹理和音效。另传错误证书指纹拒绝。已有两款 APK 在导出前后摘要未变，按原应用 ID 冷启成功。
- 分包证据：build/android-aab/7ada834c336e4744ab83044034f2cfbc。新 ID 的两份测试工程均在 MuMu Android 15、x86_64、2560×1440 实际运行，基础 APK 与 ABI 分包全部匹配。2D 进程 32148，按键后 x 从 64 变为 64.76667；3D 进程 32368，x 从 0 变为 0.16。每款都有 0/24 帧不同的 GPU 读回、120 帧日志、两条静音播放头进度。两次本地分包篡改复核均被拒绝。两套临时应用已卸载。
- 构建回归：build/aab-export/60de5ffe944e4a329138b60f8c174c34，7 个无效请求、4 个损坏归档均被拒绝。另跑 tools/android/tests/base-scene.ps1 的 27 个错误场景，已有 APK 未被覆盖。
