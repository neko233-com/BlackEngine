# Android Player

`tools/player.ps1 android -Project <项目>` 将 Wang gameplay 编译为离线 Web 运行时，并打包成 Android APK。APK 只读包内的页面、WASM 与资产，不请求 INTERNET。项目可以设置 `hud` 为 `player-position`，显示坐标并支持暂停/继续。

```powershell
pwsh -NoProfile -File ./tools/player.ps1 android -Project ./MyGame -OutDir ./build/android/MyGame
pwsh -NoProfile -File ./tools/player.ps1 android -Project ./MyGame -VerifyInstall -OutDir ./build/android/MyGame-verify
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

`tools/player.ps1 android` 的 WebView 路线只产出开发 APK，使用本机生成的调试签名；它不生成 AAB，也不提供商店上传签名。Editor Build Settings 的 APK/AAB 是另一条构建路线。Windows MuMu 与 macOS BlueStacks 验收报告按设备分别记录，不能互相替代。

普通 Android Player 不从更新源下载脚本或 WASM。需要真实设备回读时，用一次性 applicationId 工程和所选本机模拟器；不要安装到用户现有产品 ID。
