# 具名资源组：编辑、预览、发布

下文为非项目示例。游戏工程使用 [publish-bundle.ps1 -Project 与 live-graph.ps1 -Project](project-signed-updates.md)，不要把工程图当成无域示例直接发布。

项目格式 [BPK3](live-game-settings.md)、[BPK4](live-particle-settings.md) 复用 BPK2 的图节点、块和依赖检查；目录首行额外绑定倍率，默认组随项目配色选择。BPK4 还绑定十个粒子字段，不新增图节点。

一个入口：[assets/player.graph.json](../assets/player.graph.json)。`world` 共享场景和贴图；`quiet` 加入颜色；`main` 再加音效；`night` 换颜色，复用场景、贴图和音效。现在能在多个组之间切换，**每次激活一个完整组**，不是多场景同时驻留。

## 只看本次要改的资源

以下命令在 BlackEngine 根目录用 pwsh 7.5+。查询只读取图和源文件元数据，不加载 Wang、PCM、图片或二进制缓存。

```powershell
pwsh -NoProfile -File tools/read-graph.ps1 assets/player.graph.json -Inspect -AssetGroup quiet
pwsh -NoProfile -File tools/read-graph.ps1 assets/player.graph.json -Impact cues
pwsh -NoProfile -File tools/cook-graph.ps1 assets/player.graph.json -Inspect
```

第一条只输出 quiet 选中的三个 ID 和相对路径或颜色。第二条只输出引用音效的 night 和 main；`root` 表示可直接选择，`partial` 表示需要补齐的依赖。第三条实际烘焙，列出重做与复用的 ID。要改色只编辑对应的 `rgb`；要移动节点，只改所指 scene 文件中该稳定 ID 的行。不必贴入整张图或更新生成文件。

- ID 使用小写字母开头，后续允许小写字母、数字、下划线、连字符，全长 1–32。资产与组共用命名空间。相对路径从图文件所在目录起算，使用正斜线；不沿链接，不允许上跳。
- 一个资产只声明 `rgb`、`scene`、`texture` 或 `audio` 之一。RGB 为 6 位十六进制，作用于开启 `tint` 的实体（默认仅 ID 1），[当前状态](player-behavior.md)的显式 `rgb` 优先。场景、调色板或 PNG、音效表或 WAV 的格式见 [Player](players.md)。`scene`/`texture`/`audio` 的值也可写 `guid:<32位小写UUIDv4>`，由图目录下的资产 `.meta` 侧车解析（见 [资产 GUID](asset-guid.md)）；`read-graph.ps1` 在返回计划前解析为实际路径，路径引用旧图行为不变。`be asset pin PROJECT [ASSET_OR_GUID]` 可把图中的路径叶子原子转换为 GUID 引用。
- 组包含 1–32 个直接依赖。源文件可任意排序，不能重复引用、成环或缺项。多个分支可共享同一 ID；同类资产使用不同 ID 必须在上游消除冲突，不支持“最后一项覆盖”。默认和所选组必须各有颜色、场景和贴图，音效可选。
- 图与导出的 BPK2 目录各不超过 256 KiB，合计最多 512 个资产和组节点。发布全部已声明项，客户端验证所有行，但只下载所选依赖。未选组不是保密机制。

## 按目标增量打包

源文件和[导入设置](asset-guid.md)随项目保存。生成结果留在本机 `build/graph-cache`，可以重新生成。设计参考了 [Unity 的资源数据库](https://docs.unity3d.com/Manual/asset-database-contents.html)和 [Unreal Engine 的派生数据缓存](https://dev.epicgames.com/documentation/unreal-engine/using-derived-data-cache-in-unreal-engine?lang=en-US)。

```powershell
pwsh -NoProfile -File tools/be.ps1 asset cook PROJECT android main
pwsh -NoProfile -File tools/be.ps1 asset cook PROJECT ios main
pwsh -NoProfile -File tools/be.ps1 asset cook PROJECT windows main
pwsh -NoProfile -File tools/be.ps1 asset cook PROJECT android main
```

- 使用 `-Platform` 时校验资源图，只烘焙选择组引用的纹理、声音和场景。工程的主场景不同时也打入首包。小游戏直接使用原场景。签名发布仍按完整图处理。
- 纹理分开缓存解码后的各层、各压缩格式的块和按图层顺序组装的结果。键包含输入内容、实际生效的格式及相关工具版本。Android 与 iOS 设置一致时复用 ASTC，切换到 Windows 可复用解码结果。单层变化只重新处理变化的内容，数组容器按需重组。
- `cooked`、`reused` 列出资源 ID。 `texture.decoded` 和 `texture.encoded` 统计实际处理的不同层数，`cacheHit` 指数组命中，`written` 指输出文件写入。命中时仍读取输入并核对摘要。相同内容保留原文件时间。缓存丢失、校验失败或相关工具变更会触发重建。
- 首包纹理使用单级纹理，最大 2048×2048，总计最多 4194304 个像素。独立 [KTX 导出](texture-pack.md) 支持完整 mip 链。签名更新只使用 BTX1、BTX2。

## 从图构建首包

```powershell
pwsh -NoProfile -File tools/player.ps1 windows -Graph assets/player.graph.json -AssetGroup main -VerifyInstall
pwsh -NoProfile -File tools/player.ps1 android -Graph assets/player.graph.json -AssetGroup main -VerifyInstall
pwsh -NoProfile -File tools/player.ps1 web -Graph assets/player.graph.json -AssetGroup quiet
pwsh -NoProfile -File tools/player.ps1 ios -Graph assets/player.graph.json -AssetGroup night
```

`-Graph` 不与独立源参数混用。省略选择器时烘焙图中的默认组。首包独立生成 Wang 场景、纹理和音效，不依赖发布缓存或服务器。只带 `-Graph` 不启用联网，iOS 输出源码包而非 IPA。没有 BE5 的更新会恢复首包内置声音，**不是强制静音**；要让 quiet 安装后保持无声，也要以 quiet 构建首包。

## 编辑时整组热重载

```powershell
pwsh -NoProfile -File tools/live-graph.ps1 -Launch
```

先构建 Windows Player。默认启动 dist 下的 exe，也可用 `-Player` 指定安装版。每次新建隔离的 `build/graph-preview/<id>`，仅给子进程设置缓存位置。签名句柄只活在当前编辑进程；不会把预览发布到远端或覆盖已安装用户的更新记录。关闭窗口结束。无窗口单次演练用 `-MaxCommits 1`。

试改图中的默认组为 night，然后保存。监听器跟踪图、场景、场景引用的[本地 GLB](static-models.md)、贴图、音效清单及依赖 WAV，使用目录事件和周期校验。语法错误时保留上次成功版本；等价保存不增加版本。一次提交有完整的资源校验和原子替换。**不同保存动作不是一次事务**：若多个文件都要改且不希望每步可见，先准备新文件，最后原子替换引用它们的图。Windows 正常窗口约每秒检查一次更新。

烘焙缓存 `build/graph-cache` 按源内容、WAV 依赖、导入器和相关工具版本区分。命中时重验输出哈希，缺失或损坏重做；`-Rebuild` 强制重做。缓存、预览目录和发布端历史对象位于可信工作区，不在客户端 64 MiB 分块预算内，不自动清理。仅使用受信任的本地缓存；摘要不是发布者认证。

## 发布与选组

```powershell
# 本机演练：临时签名句柄，不保存私钥。
$dir = New-Item -ItemType Directory -Path ("build/demo-" + [guid]::NewGuid())
$key = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$dir/public.der", $key.ExportSubjectPublicKeyInfo())
    & ./tools/publish-bundle.ps1 -Signer $key -Version 1 -Graph assets/player.graph.json -OutDir "$dir/feed"
    $local = @{PublicKey="$dir/public.der"; Cache="$dir/cache-quiet"; AssetGroup='quiet'}
    & ./tools/update-bundle.ps1 @local -SourceDir "$dir/feed"
    & ./tools/update-bundle.ps1 @local -Offline
} finally { $key.Dispose() }
```

生产渠道需要受保护的稳定签名句柄。BE4 索引、上传顺序、灰度与回滚见 [整组更新](bundles.md)；BPK2 线格式 只扩展已签名目录。发布端对所有包按拓扑排序，分块去重，最后替换索引。默认版本须严格递增；加 `-SkipUnchanged` 可抑制目录未变的发布。

Android、Web 和导出的 iOS 工程通过构建参数 `-Bundle -UpdateUrl https://assets.example.org/game -PublicKey path/to/public.der` 启用。显式 `-AssetGroup` 固定所选 ID，省略时后续跟随签名默认组。Windows 由安装目录更新器选组，一个缓存目录绑定一个选择器，离线调用须带同样参数；不同来源或公钥也应独立缓存。显式组缺失、引用非法、签名错误、降级或同版本不同内容不得退回另一组。切换默认组需发布更高版本。

## 验收（Windows 主机，2026-12-12）

```powershell
pwsh -NoProfile -File tools/test-graph.ps1 -CheckAppleExport
pwsh -NoProfile -File tools/test-live-graph.ps1
pwsh -NoProfile -File tools/windows/test-catalog-limit.ps1
pwsh -NoProfile -File tools/android/verify-mumu-graph.ps1 -Instance 0
node --test web/catalog.test.mjs
```

- 作者侧：512 节点共享依赖、19 个拒绝用例、缓存修复、仅重烘被改场景及同大小同时间戳 WAV。iOS 检查两种导出包内的选择器、内置资产、Swift 文件哈希及 AOT/Metal 源码，**未编译或真机运行**。
- [Windows](windows-player.md)：MSI 安装验证 105 组读回；另用安装版同进程验证正常→坏编辑保持→night→恢复，GPU 读回首尾一致。第二次重烘 tile，复用场景与音效，只补颜色和贴图共 271 字节。262144 字节目录可离线恢复，262145 字节拒绝。
- [Android](android-player.md)：MuMu Android 15 x86_64 安装与离线冷启；quiet 取 3 块，默认 main 切 night 复用 3 块补 1 块。真实 ARM64 设备未验。
- [Web](webgpu-web-validation.md)：Edge 实际 WebGPU 读回、选择器隔离和断网恢复。未覆盖全部浏览器或公网 CDN。

尚未支持多场景同时驻留、任意材质集合与任意脚本热替换。每组一个场景、一张图或一组[等尺寸材质层](material-layers.md)、一个共享动态颜色槽和可选音效库。
