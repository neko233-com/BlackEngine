# 发行游戏资源更新

GPU 工程的整组更新使用 [BPK3 签名倍率与配色](live-game-settings.md)；有 `assets/particles.json` 时，即使停用也要使用 [BPK4 粒子配置](live-particle-settings.md)。先升级读取器，按客户端能力分开发布目录。

**按工程签发，不从下载地址推断游戏。** 同一个项目的标题、目录、二进制版本和构建号都可以变，applicationId 不变。发布工具先验现有头再决定是否跳过或替换。项目间误用相同的签名密钥和版本，即使资源哈希完全相同也不能互相更新。

## 发布、试装与恢复

以下在引擎目录的 pwsh 7.5+ 中执行。$project 指向游戏工程，$signer 是已打开的 P-256 ECDsa 签名句柄，$feed 是该游戏独占的本地发布目录，$der 是对应的 SPKI 公钥路径。私钥不要写入工程或传给客户端。每次正式发布递增资源版本，**不要**把安装版本号当资源版本。

```powershell
$id = (& ./tools/player-identity.ps1 -Project $project).applicationId
& ./tools/publish-bundle.ps1 -Project $project -Signer $signer -Version 1 -OutDir $feed
# 用全新隔离目录试装。下例假定目标玩家正是按这份工程配置新构建的。
$trial = [IO.Directory]::CreateTempSubdirectory().FullName
$is2d = (Get-Content -Raw -LiteralPath "$project/blackengine.project.json" | ConvertFrom-Json).template -ceq 'demo2d'
$fx = & ./tools/read-particle-settings.ps1 -Project $project -Sprites:$is2d
$client = @{ApplicationId=$id;PublicKey=$der;Cache=$trial;Sprites=$is2d;Particles=[bool]($fx -and $fx.enabled)}
& ./tools/update-bundle.ps1 @client -SourceDir $feed
& ./tools/update-bundle.ps1 @client -Offline
```

- 上例跟随签名默认组；验证其他组时给 $client 添加 AssetGroup，使用独立目录。验证已发行的玩家时按实际二进制声明 `-Particles`，不要从新版草稿推断旧包能力。安装版更新器已绑定编译能力。工程内预览用 `tools/live-graph.ps1 -Project <目录>`，每次新建临时密钥、源和缓存。
- 先分发不可变的块和目录，最后切换 bundle.txt。Android / Web / iOS 使用 `tools/player.ps1 <平台> -Project <目录> -Bundle -UpdateUrl <HTTPS根地址> -PublicKey <SPKI文件>` 构建；Windows 用安装目录内的 update-bundle.ps1 传 -UpdateUrl 和 -PublicKey，不要传 -Cache 覆盖默认位置。回滚内容须在**更高**资源版本重签。
- 独立通道用 publish-player.ps1 -ApplicationId $id 配合 -Rgb、-Mesh、-Texture 或 -Audio。多层网格及配对贴图应走 BE4。手动 -Graph 不推断工程身份，必须显式传 -ApplicationId。-Project 不接受显式 ID 覆盖。开发 APK 的签名域取最终 .dev 包名，不能复用正式包的签名。
- 引擎非项目示例继续使用无域签名，绝不作为项目的第二次验签尝试。旧项目迁移时用新发布目录重签，更新播放器与地址。旧目录、派生文件、最高版本记录不沿用也不删除；首次启动离线时只能用内置资源。旧缓存不能靠改名迁移。BEP1 在本页指签名域，不是 Windows 已废弃的同名派生包魔数。
- 仍须分开密钥、发布权限和地址。本约束防止签好之后投错包，不防有签名权限者用错误工程签名、同用户改写本地文件、同源脚本篡改或替换程序。没有实现自动密钥轮换。

## 2026-12-12 验证

- `pwsh -NoProfile -File tools/test-project-signatures.ps1`：一把临时密钥，五类更新，三种域。独立复核签名输入、错投仅提供清单、拒绝覆盖外来头、拒绝错误域离线读取以及工程图目录重定向；共 95 次拒绝。正确 v2 和删除派生文件后离线恢复通过，含 Live。原非项目测试 test-player、test-graph -CheckAppleExport 和 test-bundle -Stress（197 次 TLS 请求）通过。
- [Windows](windows-player.md)：两款原版本 MSI 重装、40/55 组 WGL 回读；70 个拒绝场景、13 次冷启含 Live。证据 build/windows/projects/isolation-168ce44ff4fd44e3a3cdcd1aded51ce5/isolation.json。
- [Android](android-player.md)：MuMu Android 15 x86_64，独立 .dev 夹具拒绝同密钥异项目 v90、无域 v91，接受正确 v2 并断源恢复。证据 build/android-bep1-game/live.log、build/android-bep1-channels/live.log。两套普通包同版本实装后分别再冷启动，未配置正式线上更新服务。
- [WebGPU](webgpu-web-validation.md)：Edge 真实 GPU，20 次错投均未请求资源，v18 成功，离线恢复。证据 build/web/identity-61c3ccc8267040eb8048cfdc92e015ac/identity.json。
- 两个项目对应的安装、四个平台产物和资源摘要：build/scope-check-garden-v2.json、build/scope-check-islands.json。Windows 上 test-apple-bridge.ps1 在非工程、-Game、-Sprites 三种模式检查导出并执行 C ABI。Mac 上 archive.ps1 会先编译执行 CryptoKit 域验证，再生成工程。**未在 Mac 编译、签名或安装，未在 iPhone 或 Android ARM64 真机验证。**

## 演出资源频道

`BEPRES1` 复用项目的 P-256 公钥和 `BEP1:<applicationId>:` 签名域。每个频道在独立目录发布一个递增的头和三份不可变对象。头同时绑定频道、版本、Timeline、Director 和后处理的字节数及 SHA-256。先上传 `.bepres` 对象，再发布 `presentation.txt`。现有 BE4 客户端继续读取 `bundle.txt`。 [发布脚本](../tools/publish-presentation.ps1)

```powershell
& ./tools/publish-presentation.ps1 -Project $project `
    -Timeline assets/cinematics/episode/main.cinematic.json `
    -Signer $signer -Version 2 -Channel main -OutDir $channelFeed
```

资源包括同名 `.director.json` 和 `assets/post.json`。关闭后处理用合法的 `enabled:false` 配置。客户端验证本地配置的项目、频道、签名和持久版本。文件验完后，Wang 在当前 tick 准备播放状态迁移。接收凭证写入成功后才让新代生效。回用旧内容也须发布为更高版本。[Wang 接收器](../src/runtime/PresentationFeed.wang)

```powershell
pwsh -NoProfile -File ./tools/test-publish-presentation.ps1
pwsh -NoProfile -File ./tools/apple/test-presentation-signed.ps1
pwsh -NoProfile -File ./tools/apple/test-metal-post-live.ps1
pwsh -NoProfile -File ./tools/ios/test-presentation-feed.ps1
```

Player 通过 `-PresentationUrl`、`-PresentationPublicKey`、`-PresentationChannel` 选择项目的演出频道。进入 Player 后，应用用签名数据更新 Timeline、Director、后处理参数、淡出和字幕。导演可用 `confirm`、`back` 及 `score`。macOS 在等待选择时也可用数字键发送对应分支的信号。2D Sprite 玩家保留自己的画布坐标。iOS 随包提供本地 Wang 解释模块，商店配置只接收演出数据。

所有 Embed 目标与 Editor 共用 [Wang 1.0.10 发布锁](../editor/wang-release.json)。Apple arm64 的签名代码接管仅用于 macOS 的受保护配置。iOS 商店包只更新资源，WBC 通过完整安装包交付。macOS Demo3D 无窗口测试验证了签名接管、拒绝不兼容候选和状态保留。

Windows 的演出频道使用 D3D12。按固定模拟 tick 提交完整的已验签快照，包括 3D 镜头、2D/3D 调色、淡出、字幕和剧情输入。当前已通过 Windows x64 生成代码交叉语法检查、着色器验证和 Apple Silicon 上的 WBC 互操作测试。以下读回命令必须在原生 Windows x64 宿主运行。它对照正式打包的签名演出镜头、调色、淡出、字幕和篡改拒绝。

```powershell
pwsh -NoProfile -File ./tools/windows/test-presentation-render.ps1
```

Android Vulkan、Linux Vulkan 与 WebGPU Player 也接入演出资源。Web 的演出模块使用随包 WBC 与 Web Embed ABI 2，远程更新只传演出数据。Windows、Linux 和 macOS 的签名 WBC 频道独立于资源频道。桌面发布按 [Kiri 增量检查](kiri.md) 验收，GPU 读回另记。
