## Context

The fixed BPK1 catalog described below remains limited to 8192 bytes. The [BPK2 extension](../asset-graph/design.md) uses the same BE4 index, chunk storage and activation contract with a signed graph and selective resolution.

BlackEngine 引擎为纯 Wang。平台 API、构建工具与引擎分离；不把语言内核变为窗口库。

## Goals / Non-Goals

目标是可安装玩家和可验证的资源更新，不复用 Unity 二进制，不宣称 API 或产物逐字节兼容。远程数据不得执行。

## Decisions

原生使用 Wang AOT；源到源后端仅在构建临时目录生成翻译单元及平台 ABI，不提交 C/C++ 工程。场景、相机、材质和软件绘制归 Wang。Web 独立使用浏览器 GPU，不用 WebView 兜底。采用带版本的签名清单和内容寻址，先用单个可见材质色值验证链路，再扩展依赖图、大包分块和灰度。

## Risks / Trade-offs

软件光栅的帧预算、宿主 ABI 变化、Android 多 ABI 与 iOS 签名均需独立验证。测试证书不用于发行；未通过真机/签名/资源压力测试不得宣称生产可用。

## 共享资产与宿主边界

编辑输入为 be.scene/1：每行一个稳定 ID 节点。构建仅允许白名单图元和数值，不把名称拼进源码。四个入口从同一文件生成临时 Wang 场景。静态数据由 Wang 展开；OpenGL、GLES、Metal、WebGPU 在场景切换时上传顶点，显示帧只更新角度、宽高比与颜色等参数。软件帧用于回归，不是 GPU 缺失时的自动回退。

BE2 为场景，BE1 为颜色，各用独立版本和签名，复用内容寻址。限制为整场景切换，详见 docs/interface-lock.md。开发预览与签名缓存隔离。生产网络、分包、长期压测和苹果设备验收仍需实测，不能从本机测试外推。

## BE3 贴图车道

输入为可读调色板、PNG 或[等尺寸数组描述](../material-layers/design.md)。导入器只在构建机解码，宿主共用有界、可直接上传的 BTX1 或 BTX2，避免在帧内解压或重传。暂不使用 GPU 压缩格式、mipmap 和模型自定义 UV，最坏每组 16 MiB（不含头），替换峰值还包括在用的旧图、暂存和签名缓存。Windows PE 的 RCDATA/301、APK 的 assets/base.betex、iOS 导出工程 Player/default.betex、Web 的 base.betex 由 tools/verify-player-texture.ps1 复核。签名版本、回退和相互独立性由 tools/test-player.ps1 与分平台安装探针复验。

## BE4 bundle protocol (normative)

- Explicit `-Bundle` build switch on tools/player.ps1 and platform builders. Android/iOS/Web require UpdateUrl + PublicKey (Android isolated development feed excepted); configuration selects bundle **instead of** independent polling. Windows updater uses tools/update-bundle.ps1 (installed alongside update-player.ps1); Windows watches active.bepack with priority over independent resources, no build flag required.
- Index `bundle.txt`: exactly `BE4:<version>:<catalogHash>:<signature>` as for BE1, no newline, maximum 192 bytes. Same pinned P-256, raw P1363 signature, sign ASCII first 3 fields. All hashes lowercase SHA256 hex. Strictly positive canonical decimal version <= 2147483647. Reject downgrade and same-version hash conflict. Identical version+hash may repair damaged local resources. No remote code.
- Catalog `<catalogHash>.becat`: ASCII up to 8192 bytes, 4 or 5 lines separated by LF, **no trailing LF**. Line 1 `BPK1:<rollout>` canonical decimal integer 0..10000 inclusive; install if persistent local random bucket (uniform 0..9999) is less than rollout. Always restore previously verified active generation offline. Lines 2..4: `BE1:3:<hash>`, `BE2:<bytes>:<hash>,<hash>,...`, `BE3:<bytes>:<hash>,<hash>,...` in this exact order, no whitespace. Optional line 5 is BE5 audio, see below. Lengths canonical decimal, same limits and semantic validation as individual resources. Each asset split independently at 262144 bytes. Exactly ceil(bytes/262144) chunk hashes in order, repeated hashes allowed. `<hash>.bechunk` must match exact expected length and digest, including final remainder. No other filenames or network locations from manifest. Commit after full validation only.
- Persist verified chunks on receipt for resume across failures and restarts. Rehash before reuse. Keep active + in-flight chunks pinned, bound chunk cache to 64 MiB (exclusive of the one assembled offline record and derived GPU data); collect unreachable chunks on update. Do not evict live data on a failed download. Data and cache names scoped by application/source. Use separate cache for probe, never modify user data. Test versions rollback via higher signed root. Production transport follows existing HTTPS policy.
- Publisher CLI (root owner): `tools/publish-bundle.ps1 -Signer $key -Version 1 -Rgb 1AFF88 -Mesh path.bemesh -Texture path.betex -OutDir path [-Audio path.beaudio] [-Rollout 10000]`. Publish immutable chunks then catalog then signed index. Windows updater `tools/update-bundle.ps1 -SourceDir path|-UpdateUrl https://...|-Offline -Cache path -PublicKey path.der [-Bucket 0]`; requires sibling update-player.ps1 for validators. Default cache same as BE1 on PC.
- Windows active.bepack (derived local override, not network): ASCII BEP2 + LE uint32 version + LE uint32 meshBytes + LE uint32 textureBytes + LE uint32 audioBytes (zero if absent) + RGB bytes then zero padding byte (=24-byte header), raw BE2, raw BE3, optional raw BE5, then 32-byte binary SHA256 over all preceding bytes. Validate before preparing both GPU objects; corrupt override leaves previous frame intact. Digest protects accidental corruption only. Signed metadata and chunks revalidated by updater.

## BE5 audio and BE4 audio dependency (normative)

- CLI tools/player.ps1 <target> -Audio assets/player.audio.json cooks a single sound bank via tools/cook-audio.ps1 [-Audio path] -OutFile path.beaudio. Platform packers receive optional -BaseAudio <absolute cooked .beaudio>. Windows PE RCDATA 302, Android assets/base.beaudio, Web base.beaudio, iOS Player/default.beaudio. No source, Node or WAV decoder in native builds.
- BAK1 bytes: ASCII BAK1 then **little endian uint32** sample rate exactly 48000, uint32 clipCount 1..64. Then for EACH clip: uint32 id 1..65535 (strictly increasing, first id 1 mandatory), uint32 frames 1..480000, then immediately its frames × 4 bytes signed PCM16 LE stereo (L,R interleaved); next clip header follows samples. Entire bank 24..6291456 bytes divisible by 4, exact end. One frame minimum: 12 + 8 + 4. Cue 1 primary click / tap / Space, cue 2 optional secondary action (context click/key 2/long press), additional IDs via internal play(id). Keep existing tap behavior. No autoplay; missing clip is silent. Existing voices retain old PCM on a swap, subsequent triggers read new bank. Bound voices, stop on suspension, no system volume/mute changes; probes can use per-voice zero output gain to avoid audible test sounds. Use real native Windows audio, Android AudioTrack etc., Web Audio API on web and AVFoundation on iOS. Log device failures without crashing graphics. Do not imply acoustic verification from PCM hashes.
- Independent signed BE5: audio.txt → <sha256>.beaudio as for BE3. Root owns tools/publish-player.ps1 -Audio <path.beaudio> and tools/update-player.ps1 -Audio writing active.beaudio. Optional input -Audio <path.beaudio> on tools/publish-bundle.ps1 adds BE5:<size>:<hash>,... as line 5 of BE4 catalog; 4 lines = use bundled baseline audio (not previous override). BE4 activation includes audio, validate all dependencies before any swap. Same 8192-byte catalog cap, same 262144-byte chunks and total 64 MiB chunk budget (two generations max 63439046 bytes). Windows local active.bepack changes to **BEP2** above, no BEP1 read fallback.
