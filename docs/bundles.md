# 整组热更新（BE4）

本页示例无项目身份。游戏工程使用[项目签名](project-signed-updates.md)，BEP1 签名域与旧版同名本地派生文件格式无关。

下文的非项目 BE4 示例有两种目录：BPK1 用于固定资源；[BPK2 具名资源组](asset-graph.md) 支持依赖图、按组选择和共享分块。项目还能使用 [BPK3 倍率](live-game-settings.md) 和 [BPK4 粒子](live-particle-settings.md)。这些格式共用灰度、下载与恢复机制，签名域不可混用。单个安装配置同一时刻只激活一组。

当几何、颜色和贴图需要同时上线时使用 BE4。一次发布由一个签名索引、一个内容寻址目录和三项必选资源与可选音效库的分块组成，播放器不执行远程代码。与独立 BE1/2/3/5 模式二选一；不是 YooAsset 二进制格式。适用于当前玩家的单场景、一个共享染色值、一个[纹理数组或单图](material-layers.md)，不是任意游戏资源包图。发布和激活前必须检查该组 BE2 需要的最高层不超过 BE3 层数。

## 1. 打包和发布

在 BlackEngine 根目录用 pwsh 7.5+。只在构建侧需要 Wang；音频、PNG 或调色板输入还需 Node。发布者持有稳定的 P-256 签名句柄，客户端只拿通过可信渠道分发的公钥。下面用一次性本地签名句柄演练；退出后不保留私钥，不可用于生产渠道。

```powershell
$ErrorActionPreference = 'Stop'
$dir = New-Item -ItemType Directory -Path ("build/rehearsal-" + [guid]::NewGuid())
$key = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$dir/public.der", $key.ExportSubjectPublicKeyInfo())
    & ./tools/cook-scene.ps1 -Scene assets/player.scene.json -OutFile "$dir/scene.bemesh"
    & ./tools/cook-texture.ps1 -Texture assets/player.texture.json -OutFile "$dir/tile.betex"
    & ./tools/cook-audio.ps1 -Audio assets/player.audio.json -OutFile "$dir/cues.beaudio"
    $release = @{Signer=$key; Mesh="$dir/scene.bemesh"; Texture="$dir/tile.betex"; OutDir="$dir/feed"}
    $local = @{PublicKey="$dir/public.der"; Cache="$dir/cache"}
    & ./tools/publish-bundle.ps1 @release -Version 1 -Rgb F45B40
    & ./tools/update-bundle.ps1 @local -SourceDir "$dir/feed"
    & ./tools/publish-bundle.ps1 @release -Version 2 -Rgb 3B91FF -Rollout 100 -Audio "$dir/cues.beaudio"
    & ./tools/update-bundle.ps1 @local -SourceDir "$dir/feed" -Bucket 99
    & ./tools/update-bundle.ps1 @local -Offline
    # 回滚：以更高版本重发旧内容，不能把索引降回 v1。
    & ./tools/publish-bundle.ps1 @release -Version 3 -Rgb F45B40
    & ./tools/update-bundle.ps1 @local -SourceDir "$dir/feed"
} finally { $key.Dispose() }
```

`cook-texture.ps1` 默认把烘焙结果按输入内容（描述文件与每层源文件）缓存在 `build/texture-cache`：切换导出平台、重复构建或 `cook-graph.ps1` 的快照拷贝只要贴图未改就直接复用，不再逐层解码 PNG。`-Rebuild` 跳过缓存重新导入，`-Cache ''` 关闭缓存；缓存目录只存在于本地构建目录，不进入发布物。

发布顺序：先上传新 `*.bechunk`，再传 `*.becat`，最后原子替换 `bundle.txt`。散列对象可长缓存，索引应禁用缓存或强制重新验证。服务器需保留仍有用户使用的旧版本对象；客户端本地回收不等于服务端回收。不要上传签名密钥、锁文件或客户端缓存。

可选第五行 BE5 与同代画面一起校验、一起切换。上例 v2 加入音频；v3 去掉音频依赖，回到内置声音或静音，不沿用 v2 的音频。Windows 本地派生文件为 BEP2，不读取旧版 BEP1。升级后用安装目录的更新器与对应公钥执行 `-Offline`，从已签名的目录与缓存块重建。

## 2. 终端配置

- Android、iOS 工程和 Web：在 [玩家构建](players.md) 命令中追加 `-Bundle -UpdateUrl https://assets.example.org/app/channel -PublicKey path/to/public.der`。启动时先读已接受的本地记录，没有记录则使用内置内容。在 BE4 模式中不并行请求四个独立清单。Web 还需配置 HTTPS 和跨域读取策略。交付的默认 APK、Web、iOS 源码包不绑定测试服务器。
- Windows：使用安装目录的 `update-bundle.ps1`，并保留同目录 `update-player.ps1` 作为资源校验器。调用方决定何时检查更新；玩家不会自行请求不受信任的地址。正常缓存是 `%LOCALAPPDATA%/BlackEngine/Player`；多应用、多公钥、多环境必须隔离缓存与发布目录。不要把手动 `-Bucket` 覆盖当成访问控制。
- `-Rollout` 范围 0..10000，按万分比。客户端持久化随机桶，只有桶号小于阈值才接收新版本。扩大范围必须增加版本号。灰度 0 不撤销已经接受的版本，回滚需发布新版本。

```powershell
$update = "$env:LOCALAPPDATA/BlackEngine Player/update-bundle.ps1"
& $update -UpdateUrl https://assets.example.org/app/channel -PublicKey path/to/public.der
& $update -Offline -PublicKey path/to/public.der
```

Windows 每次重新校验缓存签名和块摘要，从签名记录生成同目录原子替换的 `active.bepack`；该文件存在时优先于独立通道。玩家交换前检查其结构、摘要、版本及两种 GPU 资源。派生文件的尾部摘要只防损坏，**不是**防本机可写账户篡改的签名。更新器提交指针后若被终止，可用 `-Offline` 重建。渲染器分配失败与磁盘提交不是同一进程事务，显示保持旧帧；磁盘上新版本仍可在后续重新准备。

## 3. 缓存与失败边界

签名索引固定资源目录的 SHA-256，目录按顺序固定 BE1、BE2、BE3 和可选 BE5 的长度和分块哈希。每个资源单独从零开始按 256 KiB 切分；只下载缺失或损坏的块。最后一块也严格校验长度。更新中断可跨进程复用已校验块，不支持从单块内部的任意偏移续传。原始分块预算 64 MiB，最多同时固定当前和候选两代；完整派生包、GPU 缓冲、文件系统开销和临时内存另计。协议见 [OpenSpec 设计](../openspec/changes/native-players/design.md)。

## 4. 可复验证据

```powershell
pwsh -NoProfile -File tools/test-bundle.ps1 -Stress
pwsh -NoProfile -File tools/test-bundle.ps1 -Stress -Updater "$env:LOCALAPPDATA/BlackEngine Player/update-bundle.ps1"
pwsh -NoProfile -File tools/android/verify-mumu-bundle.ps1
```

- Windows 本地 HTTPS：测试进程为 127.0.0.1 创建临时证书链，限定本次请求的 CA，不改系统证书库。仅测试可使用 `-LoopbackCA`，不允许非回环地址。安装版执行 197 个本地 HTTPS 请求，含 307 拒绝、失效目录、坏块、灰度和缓存修复；两张 2048² 贴图交替时中断点在用块 33,558,755 字节，恢复复用 66 块、只取末尾 12 字节，重复内容最终去重到 5 个块。日志 `build/installed-be5.log`。
- [Windows GPU](windows-player.md)：MSI 安装后 99 组 GPU 读回，BE4 场景分别与独立基线、离线重启、回滚图像比对。与上面的 TLS 传输测试分开执行。
- [Android](android-player.md)：隔离测试包用 MuMu 本地源，缺音频末块时保留 v1；复用 5 块、只补 64284 字节，第 120 帧同时切换为 v2。坏包与灰度未命中保持 v2；去掉源后再冷启动恢复。普通 APK 另行安装并回读摘要。
- [WebGPU](webgpu-web-validation.md)：Edge 本地回环源，v2 与断网重启 GPU 原始帧一致，v3 回滚与 v1 一致。见 `build/web/webgpu-bundle.json`。
- iOS：已导出 Swift、Metal、AOT 及 Mac 归档检查脚本，尚无 Xcode 编译、签名或设备运行证据。未验证公网 CDN、密钥轮换、ARM64 真机和长时间弱网运行。

## 按字节区间读取

需要从大文件按需读取音频、过场或其他二进制数据时，可使用[加密资源包](assetbundle.md)。该独立工具保留现有 BE4 发行和签名接口。
