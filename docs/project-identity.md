# 每款游戏独立安装、升级与资源缓存

**同一款游戏，移动项目和改标题不改变 ID。不同游戏必须用不同 ID。** 模板创建时生成 ID，保存在项目根目录的 `player.settings.json`，跟项目一起纳入版本控制。原样复制整个工程得到的是**同一产品的另一个工作副本**。另发一款游戏要先换 ID，否则可能升级原来的产品。

## Hub、Editor 和 Agent

Hub 允许在创建时指定应用 ID，在最近列表按 ID 或版本搜索。重复 ID 会提示冲突；列表只覆盖 Hub 认识的工程，不是全局注册中心。Editor 的 Game / Project 面板可以查看和复制 ID，**不会自动写入**。旧工程缺少文件仍可打开，但需先初始化才能运行 GPU 游戏。

- `pwsh -NoProfile -File tools/be-cli.ps1 project -Action Info -Project build/islands` 只读返回一行 JSON，包括当前画面模式、分辨率、资源组及其直接资源 ID 和输出目录，无需编译器。
- `& ../BlackEngine-Editor/dist/BlackEngine-Editor.exe --project (Resolve-Path build/islands).Path --inspect player` 返回只读值和原始字节 SHA-256，供 Agent 判断文件是否已被其他工具更改。不要把同一文件同时交给多个写入者。

## 从新项目到验证

在引擎根目录使用 PowerShell 7.5+。先完成[工程与平台工具准备](projects.md)。下列 ID 用于示例，发布前选择自己维护的命名空间。省略 -ApplicationId 时会产生随机的开发 ID。

```powershell
$p = 'build/my-game'
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo2d -ScenePreset gameplay -ApplicationId org.example.mygame -Project $p
pwsh -NoProfile -File tools/templates.ps1 -Action Info -Project $p
```

已有项目仅当缺少此文件时执行一次，已存在则拒绝覆盖。此前以引擎示例身份安装的测试版不会自动移除，旧缓存和存档不会自动迁移。

```powershell
pwsh -NoProfile -File tools/player-identity.ps1 -Project $p -Initialize -ApplicationId org.example.mygame
```

```json
{
  "format": "be.player/1",
  "applicationId": "org.example.mygame",
  "version": "1.0.1",
  "build": 2
}
```

- `applicationId`：至少三段，用点分隔，每段 1–32 个 ASCII 小写字母或数字，以字母开头，总长 ≤96。不能以 Android 保留前缀 android 或 Windows 设备名开头，不接受引擎两个示例包名。格式校验不代表取得域名、商店 ID 或签名资格。
- `version`：三段十进制字符串，主版本 1–255、次版本 0–255、修订号 0–65535，禁止前导零。初始 1.0.0。
- `build`：1–9999 的 JSON 整数。初始 1。升级同时提高 version 与 build，保留 ID 和签名。**资源包 BE4 的版本号单独维护**。上述范围是工具约束，不是商店预检，工具没有全局发行历史。
- 标题来自 `game.settings.json` 的 title。Windows 快捷方式过滤文件名不适用的字符、截取标题并带完整 ID；iOS 拒绝在标题中嵌入 Xcode 变量替换。不得从标题推导安装目录。

只对可信工程执行构建和启动。下面两条带 -VerifyInstall 的命令会安装或更新相同 ID 的应用。安装不同 ID 不会覆盖引擎示例。安装和验证不会发布到商店。

```powershell
pwsh -NoProfile -File tools/player.ps1 windows -Project $p -VerifyInstall
pwsh -NoProfile -File tools/player.ps1 android -Project $p -VerifyInstall
pwsh -NoProfile -File tools/player.ps1 web -Project $p
pwsh -NoProfile -File tools/player.ps1 ios -Project $p
pwsh -NoProfile -File tools/verify-project-build.ps1 -Project $p -Installed -MuMu
```

跨包核对在 Windows 运行，读取默认输出目录。传 `-AppBundle` 追加 AAB 身份、签名和资源核验；`-SignerSha256` 可固定可信的上传证书指纹。-Installed 在已有安装上比对 MSI 注册、快捷方式、EXE 和更新器。-MuMu 会冷启动已安装的测试包，核对设备 APK 摘要、PackageManager 和实际 GPU 回读，不重装。若显式选择资源组，核对时也传同一 -AssetGroup。此命令不验证任意代码修改是否已编入所有平台，不替代设备运行和发布签名验证。不要同时给不同产品指定同一个 -OutDir。

## 产物与隔离

默认输出 `dist/projects/<applicationId>/<target>/`。没有 -Project 的引擎示例沿用独立的原路径。

| 平台 | 产物 | 身份与更新边界 |
|---|---|---|
| [Windows](windows-player.md) | windows/blackengine-player-版本-windows-x64.msi | UpgradeCode 和组件 GUID 仅按 ID 和角色确定；安装于 %LOCALAPPDATA%/BlackEngine/Apps/<id>，安装包自带更新器默认使用 BlackEngine/Games/<id>/BEP1。 |
| [Android](android-player.md) | android/blackengine-game.apk；另选 [AppBundle](android-app-bundle.md) 为同目录 blackengine-game.aab | 包名、versionName、versionCode 分别映射 ID、version、build；私有 no_backup 缓存。 |
| [Web](webgpu-web-validation.md) | web/index.html | 启动页带标题、ID、版本和构建号，同源 IndexedDB 记录按项目隔离。更改站点源不能共享原浏览器存储。 |
| iOS | ios/BlackEngine-iOS.zip | XcodeGen 的 bundle ID、版本、构建号和显示名称。Mac 执行包内 archive.ps1 时将签名应用的 Info.plist 与包内 player-identity.json 比较。这里不是 IPA，也未验证 iOS 安装。 |

**[项目签名](project-signed-updates.md)**：项目构建的 BE1–5 签名绑定本机应用 ID，拒绝同密钥异项目包及无域旧包。仍应分开密钥、发布地址和缓存；同源脚本之间没有安全隔离。Windows Live 使用独立会话、公钥和工作进程，不操作安装版缓存。

## 本机复验 · 2026-12-12（首次身份升级，早于 BEP1 签名上线）

初始样本为 build/garden（2D）、build/islands（3D），均 1.0.0 / 1。升级使用独立副本，Garden 的最终源码在 build/garden-v2（1.0.1 / 2）。两款游戏分别保留在 Windows 和默认 MuMu 中。初次构建和复验夹具见各平台链接；下面的安装测试以保留的两份安装及产物为前提。

```powershell
pwsh -NoProfile -File tools/test-player-identity.ps1 -Installed
pwsh -NoProfile -File tools/windows/test-project-install.ps1
pwsh -NoProfile -File tools/android/verify-mumu-identity.ps1 -VerifyExisting
pwsh -NoProfile -File tools/verify-project-build.ps1 -Project build/garden-v2 -Installed -MuMu
pwsh -NoProfile -File tools/verify-project-build.ps1 -Project build/islands -Installed -MuMu
```

| 证据 | 结果 |
|---|---|
| 身份契约 | 51 个拒绝场景（含检查旧项目对新版产物的拒绝），含歧义字段、非法包名、过长文件、硬链接和重复初始化。迁移旧工程、移动、改标题、Unicode 标题导出通过。用旧 garden 项目核对新产物时正确拒绝版本不符。 |
| Windows | Garden 和 Islands 安装后分别 40 / 55 组 WGL 回读，另有 8 次跨应用读回。Garden 升级保留缓存，断源可恢复；Islands 的安装、快捷方式和缓存哈希不变。见 build/windows/projects/isolation-3a8176d8f17a4100910b261e06246663/isolation.json。 |
| Android | MuMu Android 15 x86_64 实装，Garden UID 10081、Islands 10083。Garden 升级后回读首次探针 build=1；Islands APK 摘要和私有标记不变。见 build/android-identity/coexistence.json。只证明该标记和包隔离，不用标记冒充游戏存档。 |
| WebGPU | Edge 同源、相同密钥与地址的隔离夹具：Garden 恢复资源 v17，拒绝 v16，应用 v18；Islands 仍为 v4。见 build/web/identity-40bd1f720c65423b83ce9e9868b4f541/identity.json。 |
| 交付物 | 两份 MSI 产品、APK、HTML 和 iOS 工程配置与各自工程一致。每款游戏的 BE2、纹理和音频都逐一比对了 EXE、已装 EXE、APK、Web 和 iOS 源包。完整 SHA-256：build/identity-check-garden-v2.json 和 build/identity-check-islands.json。 |

仍需 Apple 工具链、物理设备、生产签名和正式线上服务验收。未做旧示例与新 ID 间的数据迁移或任意第三方安装包兼容。
