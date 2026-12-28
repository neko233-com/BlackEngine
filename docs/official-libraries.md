# 官方 Wang 库（BlackEngine vendoring）

BlackEngine 以纯源码 vendoring 方式接入 `github.com/neko233-com` 官方库，不引入外部运行时或 C 依赖；每个官方库都保留自身 README、`wang.toml` 与上游测试，包内测试 VM + native（Cranelift AOT）双模式通过。

| 库 | 版本 / commit | 用途 | 接入点 |
| --- | --- | --- | --- |
| `packages/wang-lz4` | v0.1.0 `7467c07` | 纯 Wang LZ4 raw block 压缩/解压（严格边界、输出上限） | `src/tools/Lz4Codec.wang`、`be` 离线工具链 |
| `packages/wang-protobuf` | v0.1.0 `161287b` | Protocol Buffers proto3 wire 编解码（依赖 wang-bytes） | 待网络协议层使用 |
| `packages/wang-crypto` | v0.2.0 | AES-128/192/256 ECB/CBC/CTR + PKCS#7、HKDF-SHA256、PBKDF2、常量时间 hex 比较 | ZIP AES、存档/网络加密层 |
| `packages/wang-mongo` | v0.1.0 `b7e35f6` | BSON 编解码 + MongoDB OP_MSG 明文 TCP 客户端（Ping/Hello/Insert/Find/Count/DeleteOne） | 待服务端工具/运营工具使用 |
| `packages/wang-tiled` | v0.1.0 `2979950` | Tiled JSON 地图加载（tilelayer/objectgroup/GID/对象） | 待 2D 关卡导入 |
| `packages/wang-obj` | v0.1.0 `063d15a` | Wavefront OBJ 解析（v/vt/vn/f、负索引、三角化、包围盒） | 待模型导入兜底 |
| `packages/wang-gltf` | v0.3.0 `9fb5739` | glTF 2.0 / GLB 解析与 buffer 处理 | `src/tools/GltfInspect.wang`、`be asset gltf` |
| `packages/wang-aseprite` | v0.3.0 `afe7753` | `.aseprite` 解析（帧/图层/cel/tag/palette/slice/tilemap）与 RGBA 合成 | `AsepriteImport`、编辑器 `.aseprite` 预览 |
| `packages/touch-framework` | v0.1.0 `d4f8465` | 纯 Wang 确定性多点触控（Tap/Double Tap/Long Press/Swipe/Drag/Pinch/Rotate、固定/浮动摇杆、命中区域优先级） | 8 平台模块技能默认引用；VM/native 8/8 |
| `packages/blackengine-tween` | v0.1.1 `a17a267` | 引擎专属补间运行时（显式建池、独立 UID、8 种缓动、循环/乒乓、owner/tag 批量销毁、完成监听） | UI 动画/过场/相机；VM/native 各 13 项，含并发 UID 和资源用例 |
| `packages/blackengine-fsm` | v0.1.0 `97305f0` | 引擎专属确定性 FSM（扁平迁移表、优先级、守卫、超时迁移、预分配事件队列、生命周期监听） | AI/角色/玩法状态流转；VM/native 4/4 + 资源/夹具 |
| `packages/blackengine-dialog` | v0.1.0 `75ca135` | 引擎专属对话框运行时（打字机、自动推进、条件选项、历史回放、变量条件、事件队列） | 对话 UI/剧情交互；VM/native 5/5 + 资源/夹具 |
| `packages/blackengine-story` | v0.1.0 `716398c` | 引擎专属剧情脚本运行时（Story233 风格 Markdown DSL、节点图、条件选项、命令分发、delay/video/background） | 剧情系统/过场编排；VM/native 4/4 + 资源/夹具 |
| `packages/blackengine-drawcardbox` | v0.1.0 `c987e17` | 引擎专属抽卡盒子（加权卡池、单抽保底、十连保底、UP 50/50 歪了必中、重复转碎片、确定性 RNG、历史、JSON 配置） | 抽卡/招募/奖励展示；VM/native 4/4 + 资源/夹具 |
| `packages/blackengine-loottable` | v0.1.0 `c349282` | 引擎专属掉落表（加权、确定性 RNG、数量区间、逐条目保底、保底次数、最少抽取次数、JSON 配置） | 怪物/宝箱掉落；VM/native 4/4 + 资源/夹具 |
| `packages/blackengine-savesystem` | v0.1.0 `4f85dba` | 引擎专属存档槽系统（JSON 槽位、校验和、版本迁移链、自动存档轮换、槽位上限、JSON 配置） | 存档/云存档；VM/native 5/5 + 资源/夹具 |
| `packages/blackengine-input` | v0.1.1 `17f57fd` | 引擎专属输入动作系统（上下文栈、多键绑定、改键、输入缓冲、消费、轴辅助、事件日志、JSON 配置） | 玩家输入/改键/按键缓冲；VM/native 各 6 项，含零缓冲和解绑 |
| `packages/blackengine-camera2d` | v0.1.1 `baf208a` | 引擎专属 2D 相机（整数像素、死区跟随、平滑、边界钳制、缩放、确定性震屏、坐标转换、JSON 配置） | 2D 跟随相机/震屏/缩放；VM/native 各 4 项，含资源用例 |
| `packages/blackengine-inventory` | v0.1.1 `96b470e` | 引擎专属背包（物品定义、堆叠槽位、负重、锁定槽、容器转移、带回滚合成、事件日志、JSON 配置） | 背包/仓库/合成；VM/native 各 5 项，含重复材料校验 |


| `packages/wang-fixed` | v0.1.0 `e3b8e0e` | Q16.16 定点数学、Vec2、三角函数 | 确定性模拟基础库 |
| `packages/wang-spatial` | v0.1.0 `0327483` | AABB、圆、Ray-AABB 相交 | 2D 碰撞/拾取 |
| `packages/wang-pathfinding` | v0.1.0 `2f7f214` | 网格 A* + 曼哈顿启发 | AI 寻路 |
| `packages/wang-noise` | v0.1.0 `c8c60f8` | 确定性 Value/FBM/Worley 噪声 | 程序化地形/纹理 |
| `packages/wang-websocket` | v0.1.0 `790f39c` | RFC 6455 握手与帧编解码 | 网络层 |
| `packages/wang-http` | v0.1.0 `9aebd15` | HTTP 请求/响应构建与渲染、分段路由、chunked/重定向/表单/multipart 客户端 | `tests/SharedLibraries.test.wang`、网络层 |
| `packages/wang-msgpack` | v0.1.0 `4c8fee1` | MessagePack 编解码（依赖 wang-bytes） | 线协议/存档 |
| `packages/wang-yaml` | v0.1.0 `95d2bd5` | 安全 YAML 子集解析 | 配置/工具 |
| `packages/wang-xml` | v0.1.0 `3651423` | XML DOM 解析与序列化 | 资源导入 |
| `packages/wang-json` | v0.1.1 `cf8876d` | JSON 容器、序列化、指针和索引校验 | 游戏配置和组合库测试 |
| `packages/wang-json-schema` | v0.1.0 `5b79515` | JSON Schema 子集校验 + JSON Pointer（依赖 wang-json） | 配置校验 |
| `packages/wang-deflate` | v0.3.1 `365e7ca` | DEFLATE/LZ77/fixed-Huffman/zlib/gzip、Adler-32/CRC32/ISIZE 校验（依赖 wang-bytes、wang-crc） | ZIP/OOXML/压缩基础库 |
| `packages/wang-archive` | v0.9.1 `6e5c708` | ZIP/ZIP64、stored/DEFLATE、ZipCrypto + WinZip AES-2 读写、CRC32、XZ/Zstd/Brotli 容器（依赖 wang-deflate/wang-crypto） | 资源打包、Office 包读写、旧加密包恢复、压缩归档 |
| `packages/wang-kdf` | v0.1.0 `0a1d1e6` | PBKDF2-HMAC-SHA256 | 存档/凭据派生 |
| `packages/wang-cron` | v0.1.0 `1beb3e6` | 5 字段 cron 解析/匹配（已迁移当前 Wang 语法） | 定时任务 |
| `packages/wang-timerwheel` | v0.1.0 `ae52ef7` | 确定性时间轮 | 游戏定时器 |
| `packages/wang-font` | v0.1.0 `101e42f` | TTF/OTF sfnt 表解析（依赖 wang-bytes） | 字体管线 |
| `packages/wang-image` | v0.1.0 `0771958` | PNG/JPEG/GIF/BMP 头探测（依赖 wang-bytes） | 资产管线 |
| `packages/wang-audio` | v0.1.0 `3a3efc8` | WAV 头解析与音频魔数检测（依赖 wang-bytes） | 音频管线 |
| `packages/wang-behaviortree` | v0.1.0 `2143959` | 行为树运行时 + 黑板 | AI |
| `packages/wang-ecs` | v0.1.0 `85d8721` | 轻量 ECS | 玩法框架 |
| `packages/wang-replay` | v0.1.0 `66b31f1` | 确定性输入帧回放 + SHA-256 校验 | 回放/锁步 |

## LZ4 离线 CLI

```bash
wang build-bin src/tools/Lz4Codec.wang --no-plugins -o build/lz4-tool
./build/lz4-tool/blackengine compress input.bin out.lz4
./build/lz4-tool/blackengine decompress out.lz4 restored.bin 1048576
```

- 输出单行 JSON `blackengine.lz4/1`，包含 action、inputBytes、outputBytes、sha256。
- 解压默认上限 64 MiB，可传 `[maxOutput]`；坏块报 `Invalid LZ4 block at <offset>` 且不写输出文件。
- 实测 fixture（124 B 文本）：压缩 74 B，SHA-256 `8303d0d4…a19ec4`；解压回 124 B，SHA-256 `e927069a…79edb2`；坏块拒绝 1 项。
- 三平台产物：macOS Mach-O 210,056 B（0.20 MB）、Linux ELF 79,152 B（0.08 MB）、Windows PE 745,187 B（0.71 MB），三端输出摘要一致。

## 测试

```powershell
# 根冒烟（6 库各 1–2 组用例）
wang test tests/OfficialLibraries.test.wang -j 2
wang test tests/OfficialLibraries.test.wang -j 2 --native
# 包内上游测试
cd packages/wang-lz4 && wang test tests -j 2 --native
# 交叉 suite 已包含 LZ4 压缩/解压/坏块拒绝
pwsh -NoProfile -File tools/test-cross-linux.ps1
pwsh -NoProfile -File tools/test-cross-windows.ps1
```

实测（2026-12-20）：`wang-lz4` 5/5、`wang-protobuf` 5/5、`wang-crypto` 6/6、`wang-mongo` 2/2、`wang-tiled` 4/4、`wang-obj` 6/6，VM+native 全通过；根 `OfficialLibraries.test.wang` 8/8 VM+native。触摸框架 `packages/touch-framework` 8/8 VM+native，根 `tests/TouchFrameworkPackage.test.wang` 1/1 VM+native。

边界：`wang-mongo` 仅明文 OP_MSG，无 TLS/SCRAM；`wang-crypto` 无 AES-GCM/ChaCha20；`wang-protobuf` 不含 schema/descriptor 生成与浮点位转换；`wang-tiled` 支持 Tiled JSON（数组/CSV data）与 TMX XML 子集（csv/内联 tile/objectgroup 基础对象），不含 tileset/terrain/base64 deflate-zlib/chunked infinite/polygon；`wang-obj` 支持 OBJ/MTL 常用子集，不含贴图/bump/反射。LZ4 目前是离线工具与官方库能力，尚未接入 `.assetbundle` 流压缩（该路径当前由 JS 端 gzip/自定义容器负责）。

## 资产 CLI：OBJ / Tiled

```powershell
pwsh -NoProfile -File ./tools/be.ps1 asset obj PROJECT assets/models/hero.obj
pwsh -NoProfile -File ./tools/be.ps1 asset tiled PROJECT assets/maps/level.json
```

- `asset obj`：调用 vendored `wang-obj` 的 `ObjInspect` native 工具，输出 `blackengine.obj/1`（vertices/texCoords/normals/faces/triangles、AABB min/max XYZ、`materials`、`mtlFiles`、`mtlMaterials`、`missingMtlFiles`、`undefinedMaterials`、`materialData`），读取同目录 `mtllib` 指定的 `.mtl`（拒绝路径穿越/绝对路径/非法名字），校验通过后补 `.meta` GUID 侧车；无顶点 OBJ 拒绝。
- `asset tiled`：调用 vendored `wang-tiled` 的 `TiledInspect` native 工具，输出 `blackengine.tiled/1`（width/height/tileWidth/tileHeight/orientation/renderOrder/infinite/tileLayers/objectLayers/tiles/usedTiles/objects），缺尺寸或非法 JSON 拒绝且不写 `.meta`。
- 两者与 `asset gltf` 共用项目根校验、链接/`..`/`~`/64 MiB 上限规则；`tools/test-text-asset.ps1` 实测 4 资产/4 GUID、OBJ MTL 2 材质（含缺失 MTL/未定义材质报告）、Tiled 4 格/3 使用格/2 对象、12 项拒绝通过。

## 存档编解码 CLI：SaveCodec

`src/tools/SaveCodec.wang` 组合 `wang-lz4` + `wang-crypto`：LZ4 压缩 → AES-256-CBC（PKCS#7，HKDF-SHA256 派生 enc/mac 子密钥，随机 16B salt + 16B IV）→ HMAC-SHA256（覆盖 magic+salt+iv+ciphertext）。文件头 magic `BESV1`，密钥参数为 64 位 hex；解密先常量时间校验 MAC，失败不写输出。

```powershell
pwsh -NoProfile -File ./tools/test-save-codec.ps1
```

- 实测：640 B JSON → 149 B 密文，往返 SHA-256 一致；错误密钥、篡改密文、非法密钥 hex 3 项拒绝且不写输出；native 宿主工具 0.24 MB。
- 顺带修复官方 `wang-crypto` 的 `RandomHex` 会带入 UUID 连字符的问题（上游 `c252e2b`，vendored 同步，测试改为逐字符校验仅含 hex）。



## 网络、办公、OCR 与音视频扩展（2026-12-21）

新增二方库 `wang-grpc`、`wang-office`、`wang-ocr`、`wang-av` 与第三方库 `hrouter-wang`、`wwise-wang`，均已 vendoring 到 `packages/`，并在 `tests/SharedLibraries.test.wang` 覆盖 VM + native 6/6。

| 库 | 分类 | 版本 / commit | 能力 |
| --- | --- | --- | --- |
| `packages/hrouter-wang` | 第三方 | v0.2.0 `3d8942d` | Gin 风格路由：`:param`、`*wildcard`、`Group`、中间件链、`Lookup`/`NoRoute` |
| `packages/wang-grpc` | 二方 | v0.5.0 `71d0ca3` | gRPC 帧编解码、MethodPath、17 个状态码与重试/HTTP 映射、HTTP/2 连接与流控状态机、HPACK/Huffman、h2c TCP unary 真实传输（依赖 wang-bytes） |
| `packages/wwise-wang` | 第三方 | v0.3.0 `b3272aa` | WEM RIFF/RIFX 头解析、BNK 块枚举、FNV-1 32 位 short ID（依赖 wang-bytes） |
| `packages/wang-office` | 二方 | v0.7.0 `6cff092` | DOCX/XLSX/PPTX 读写、DOCX 富文本/表格、XLSX 公式/样式/富文本/图表/透视表、OOXML 媒体提取、DEFLATE/ZIP64 包生成 |
| `packages/wang-ocr` | 二方 | v0.3.0 `4e9f73f` | 灰度、Otsu/Threshold、4 连通域外接框、阅读序排序（依赖 wang-bytes） |
| `packages/wang-av` | 二方 | v0.3.0 `f684901` | PCM16 WAV 编解码头、单声道重采样、MP4/ADTS/MPEG 头枚举与时长、AAC 帧/H.264 NAL 基础解析（依赖 wang-bytes） |

命名约定：二方库统一 `wang-` 前缀；第三方库使用 `*-wang` 后缀（如 `hrouter-wang`、`wwise-wang`）。全部为纯 Wang、零 C 依赖，VM 与 native（Cranelift AOT）双模式通过。

### 资源目录与验证约定（2026-12-21）

- 每个库默认资源放 `src/resources/`：必带 `manifest.json`（`name`、`version`、`kind`、`entry`、`capabilities`），按需带默认配置/模板（如 `default-routes.txt`、`presets.json`、`template.txt`）。
- 测试资源单独放 `tests/resources/`，与默认资源目录隔离；测试通过沙箱 `io.read_all` 读取并做真实解析/往返验证，不把测试夹具混进默认资源。
- 每个库提供 `src/Resources.wang`：`ManifestJson`、`ValidateManifest` 及库专属校验（路由表、gRPC 帧、WEM/BNK、Office 文本往返、OCR 预设/图像尺寸、音视频格式识别）。
- 上游 `tests/Resources.test.wang` 与 BlackEngine `tests/SharedLibraries.test.wang` 均覆盖资源清单与夹具验证（VM + native 7/7）。

## 压缩与标准 OOXML（2026-12-21）

当前版本：`wang-deflate` v0.3.1 `365e7ca`、`wang-archive` v0.9.1 `6e5c708`、`wang-crypto` v0.2.0、`wang-office` v0.7.0 `6cff092`。

- `wang-deflate`：解压支持 stored/fixed-Huffman/dynamic-Huffman block、LZ77 重叠复制、zlib Adler-32、gzip CRC32/ISIZE 与可选 header 字段跳过；压缩使用确定性 greedy LZ77 + fixed-Huffman，并提供 zlib/gzip 打包。
- `wang-archive`：EOCD/ZIP64 locator/ZIP64 EOCD + central directory extra 解析，支持 method 0/8 读取、CRC32 与长度校验；`AddStored`/`AddDeflated`/`Build` 支持 ZIP/ZIP64 写入与经典阈值自动升级；`ParseWithPassword` 支持传统 ZipCrypto 解密和口令校验，AES 加密、加密写出和未知压缩方法仍显式拒绝。
- `wang-office`：可读取真实 DEFLATE 压缩 DOCX/XLSX/PPTX，生成器写 DEFLATE parts；支持 UTF-8 文本往返、XLSX `sheet!cell` 公式源码提取，以及 `word/xl/ppt/media` 二进制枚举/提取。公式求值、样式、图表、媒体编解码和完整 OOXML 对象模型仍未实现。
- 压缩写出已用系统 `gzip -t`、`Compress::Zlib`、`unzip -t` 交叉验证；ZIP64 强制写出夹具也通过系统 `unzip -t` 与内容比对。三个库均带资源清单、`Resources.wang` 和独立测试夹具。

## 最新 vendoring 同步（2026-12-21 晚）

已将 `wang-archive` v0.8.0、`wang-crypto` v0.2.0、`wang-deflate` v0.3.0、`wang-office` v0.7.0、`wang-grpc` v0.3.0、`wang-av` v0.3.0、`wang-ocr` v0.3.0、`wwise-wang` v0.3.0 全部源码与 `README.md`/`README-CN.md`、`src/resources/`、`tests/resources/` 同步进 `packages/`。根 `wang.toml` 增加 `crypto = { path = "packages/wang-crypto" }` 以解析 `wang-archive` 的本地依赖。`tests/SharedLibraries.test.wang` 新增 XZ/Zstd 容器往返断言，VM 7/7、native 7/7。

边界：XZ 为容器层（无 LZMA2 熵编码），Zstd 支持 raw/RLE block 与可选 checksum 跳过（压缩块熵解码返回不支持）；AAC/H.264/Wwise 为头与帧结构级解析，不含频谱/像素级解码；OCR 为灰度/阈值/连通域/模板管线，不含中文模型；Office 公式为源码级读写而非求值引擎。

## 2026-12-21 追加：Brotli 与 HTTP/2 状态机

- `wang-archive` v0.9.0 `a466d92`：新增 `src/Brotli.wang` 与 `BrotliIsBrotli`/`BrotliCompress`/`BrotliDecompress`/`BrotliDecompressResult`，RFC 7932 uncompressed meta-block 流读写，writer 已由系统 `brotli` CLI 解码验证，新增 `tests/resources/brotli_sample.br.hex` 夹具；Archive 测试 VM/native 12/12。
- `wang-grpc` v0.5.0 `71d0ca3`：新增 `src/Connection.wang` 与 `NewHttp2Connection`/`Http2OpenStream`/`Http2AcceptPeerStream`/`Http2GrantSend`/`Http2ApplyWindowUpdate`/`Http2ApplyPeerInitialWindow`/`Http2SetPeerMaxFrameSize`/`Http2ConsumeRecv`/`Http2ReplenishRecv`/`Http2ResetStream`/`Http2CloseStream`/`Http2StartGoAway`，覆盖连接与流级流控窗口、SETTINGS 增量、帧大小上限、流生命周期与 GOAWAY；Grpc 测试 VM/native 6/6。
- BlackEngine `tests/SharedLibraries.test.wang` 追加 Brotli 与 HTTP/2 连接状态机冒烟断言，根 `wang.toml` 已含 `crypto` 本地依赖，VM/native 7/7。

### 追加：h2c 真实传输（2026-12-21）

`wang-grpc` v0.5.0 `71d0ca3` 新增 `src/Transport.wang`：`NewH2cClient(addr)` 建立 TCP 连接并完成 HTTP/2 prior-knowledge preface + SETTINGS 握手；`H2cUnaryCall` 发送 HPACK HEADERS 与 gRPC DATA 帧，处理 SETTINGS ACK、PING ACK、WINDOW_UPDATE、RST_STREAM、GOAWAY，并聚合响应 DATA 与 trailers（grpc-status/grpc-message）；`H2cClose` 关闭连接。已通过本机 TCP 回环 HTTP/2 服务端夹具实测：返回 headers `:status 200`、DATA gRPC 帧 `00000000026869`、trailers `grpc-status: 0`，单测 live_h2c_unary 通过；Grpc 自有测试 VM/native 6/6。

## 追加：wang-http 内置二方库

`packages/wang-http`（上游 `github.com/neko233-com/wang-http`，`9aebd15`）已 vendoring 进 BlackEngine：HTTP 请求/响应构建、路由、明文 HTTP 客户端、chunked、重定向、urlencoded 表单与 multipart。自有测试 VM 12/12；SharedLibraries 新增请求渲染与响应解析断言，VM/native 7/7。

## 全量官方基础库补全（2026-12-21）

将剩余 26 个官方二方库全部 vendoring 到 `packages/`，BlackEngine 现已覆盖 `wang/libraries/` 全部官方库（0 缺失）：

| 库 | 能力 |
| --- | --- |
| `packages/wang-base64` | Base64 编码/URL-safe/解码校验 |
| `packages/wang-bloom` | Bloom Filter |
| `packages/wang-bytemsg233` | varint/zigzag 二进制读写 |
| `packages/wang-cache` | TTL 内存缓存 |
| `packages/wang-codec` | ULEB128/SLEB128/ZigZag/Base58/Base62 |
| `packages/wang-csv` | CSV 解析/序列化/对象表 |
| `packages/wang-guava` | 字符串/集合工具集 |
| `packages/wang-id` | Snowflake ID 与 Base62 |
| `packages/wang-jwt` | HS256 JWT 签发/校验/Claim |
| `packages/wang-kafka` | Kafka 协议原语与帧 |
| `packages/wang-log` | 结构化日志与级别过滤 |
| `packages/wang-mail` | SMTP 消息构建与命令 |
| `packages/wang-mysql` | MySQL 转义/查询构建/协议 |
| `packages/wang-orm` | 实体 DDL/DML SQL 生成 |
| `packages/wang-otel` | OTel 指标/Span JSON 导出 |
| `packages/wang-pg` | PostgreSQL 协议消息与 SCRAM |
| `packages/wang-pool` | 对象/连接池 |
| `packages/wang-prometheus` | 指标注册表与文本暴露 |
| `packages/wang-qcp` | QCP 包编解码与帧收发 |
| `packages/wang-redis` | RESP 编解码与命令构建 |
| `packages/wang-retry` | 指数/线性退避与抖动 |
| `packages/wang-ringbuffer` | 环形缓冲区 |
| `packages/wang-semver` | SemVer 解析/比较/约束 |
| `packages/wang-timeutil` | 日期/时长工具 |
| `packages/wang-url` | URL 解析与 Percent/Query 编解码 |
| `packages/wang-uuid` | UUID v4/v7 与校验 |
| `packages/wang-validation` | 邮箱/URL/手机号/范围校验 |

每个库保留上游 `wang.toml`、`src/`、`tests/`、`README.md`、`README-CN.md`；各自测试 VM 全部通过（3–9 用例/库）。`tests/SharedLibraries.test.wang` 增加 `all_official_infrastructure_libraries_work_together` 覆盖全部 26 库的确定性冒烟断言，根测试 VM 8/8、native 8/8。


## 2026-12-21 追加：BlackEngine-* 引擎专属玩法库（5 个）

旧通用 `wang-fsm` / `wang-loot` / `wang-tween` / `wang-dialogue` 已从 BlackEngine vendoring 中移除（旧远端待组织管理员清理），由面向游戏引擎性能与工作流设计的 `BlackEngine-*` 库替代并全部 vendoring 进 `packages/`。每个库包含双语 `README.md` + `README-CN.md` 切换、默认资源 `src/resources/`（`manifest.json` + 默认配置）、独立测试夹具 `tests/resources/`，资源校验复用 `wang-json`（`wjson`）：

| 库 | 仓库 | 核心测试 | 资源/夹具 |
| --- | --- | --- | --- |
| `BlackEngine-Tween` | https://github.com/neko233-com/BlackEngine-Tween | 5/5 | 1/1 + 1/1 |
| `BlackEngine-FSM` | https://github.com/neko233-com/BlackEngine-FSM | 4/4 | 1/1 + 1/1 |
| `BlackEngine-Dialog` | https://github.com/neko233-com/BlackEngine-Dialog | 5/5 | 1/1 + 1/1 |
| `BlackEngine-Story` | https://github.com/neko233-com/BlackEngine-Story | 4/4 | 1/1 + 1/1 |
| `BlackEngine-DrawCardBox` | https://github.com/neko233-com/BlackEngine-DrawCardBox | 4/4 | 1/1 + 1/1 |

每个库的 VM + native 双模式测试全部通过（共 15 个测试文件、33 用例）。根 `tests/SharedLibraries.test.wang` 的 `new_gameplay_libraries_work_together` 与 `vendored_resources_and_fixtures_validate` 已切换到上述 5 个引擎库，覆盖运行时冒烟与默认/夹具资源校验；根测试 VM 9/9、native 9/9 通过。


## 2026-12-21 追加：BlackEngine-* 引擎运行时库（5 个，第 2 批）

面向游戏引擎运行时补齐掉落表、存档槽、输入、2D 相机与背包系统。每库均包含双语 `README.md` / `README-CN.md` 切换、默认资源 `src/resources/`、独立测试夹具 `tests/resources/`，资源校验复用 `wang-json`（`wjson`）；旧 `BlackEngine-Save`（文本存档格式）保留不动，新库命名为 `BlackEngine-SaveSystem` 以避免冲突。

| 库 | 仓库 | 核心测试 | 资源/夹具 |
| --- | --- | --- | --- |
| `BlackEngine-LootTable` | https://github.com/neko233-com/BlackEngine-LootTable | 2/2 | 1/1 + 1/1 |
| `BlackEngine-SaveSystem` | https://github.com/neko233-com/BlackEngine-SaveSystem | 3/3 | 1/1 + 1/1 |
| `BlackEngine-Input` | https://github.com/neko233-com/BlackEngine-Input | 2/2 | 1/1 + 1/1 |
| `BlackEngine-Camera2D` | https://github.com/neko233-com/BlackEngine-Camera2D | 2/2 | 1/1 + 1/1 |
| `BlackEngine-Inventory` | https://github.com/neko233-com/BlackEngine-Inventory | 2/2 | 1/1 + 1/1 |

每个库 VM + native 全部通过（共 15 个测试文件、26 用例）。根 `tests/SharedLibraries.test.wang` 新增 `engine_runtime_libraries_work_together` 并扩展 `vendored_resources_and_fixtures_validate`，根测试 VM 10/10、native 10/10 通过。

## 2026-12-21 追加：BlackEngine-* 引擎系统与玩法运行时库（5 个，第 2 批）

补齐 Buff、i18n、Quest、SceneFlow 与 AudioMixer 五个引擎系统库；按用户要求 `Localization` 命名为 `BlackEngine-i18n`。每库包含双语 `README.md` / `README-CN.md` 切换、默认资源 `src/resources/`、独立测试夹具 `tests/resources/`，资源校验复用 `wang-json`（`wjson`）。

| 库 | 仓库 | 核心测试 | 资源/夹具 |
| --- | --- | --- | --- |
| `BlackEngine-Buff` | https://github.com/neko233-com/BlackEngine-Buff | 2/2 | 1/1 + 1/1 |
| `BlackEngine-i18n` | https://github.com/neko233-com/BlackEngine-i18n | 2/2 | 1/1 + 1/1 |
| `BlackEngine-Quest` | https://github.com/neko233-com/BlackEngine-Quest | 2/2 | 1/1 + 1/1 |
| `BlackEngine-SceneFlow` | https://github.com/neko233-com/BlackEngine-SceneFlow | 2/2 | 1/1 + 1/1 |
| `BlackEngine-AudioMixer` | https://github.com/neko233-com/BlackEngine-AudioMixer | 2/2 | 1/1 + 1/1 |

每个库 VM + native 全部通过（共 15 个测试文件、26 用例）。根 `tests/SharedLibraries.test.wang` 新增 `batch2_engine_systems_work_together` 并扩展 `vendored_resources_and_fixtures_validate`，根测试 VM 11/11、native 11/11 通过。

## 2026-12-21 追加：BlackEngine-* 引擎运行时库（3 个，第 3 批）

补齐计时器、属性与伤害计算三个引擎运行时系统。每库包含双语 `README.md` / `README-CN.md` 切换、默认资源 `src/resources/`（`manifest.json` + 默认配置）、独立测试夹具 `tests/resources/`，资源校验复用 `wang-json`（`wjson`）。

| 库 | 仓库 | 核心测试 | 资源/夹具 |
| --- | --- | --- | --- |
| `BlackEngine-Timer` | https://github.com/neko233-com/BlackEngine-Timer | 3/3 | 1/1 + 1/1 |
| `BlackEngine-Stat` | https://github.com/neko233-com/BlackEngine-Stat | 3/3 | 1/1 + 1/1 |
| `BlackEngine-Damage` | https://github.com/neko233-com/BlackEngine-Damage | 3/3 | 1/1 + 1/1 |

`BlackEngine-Mail` 与 `BlackEngine-Shop` 属于游戏业务逻辑，不属于引擎通用库，已从本地、vendoring 与文档中移除。每个库 VM + native 全部通过（共 9 个测试文件、15 用例）。根 `tests/SharedLibraries.test.wang` 的 `batch3_engine_collection_work_together` 与 `vendored_resources_and_fixtures_validate` 覆盖上述 3 库，根测试 VM 12/12、native 12/12 通过。

## 2026-12-21 追加：PBR 通用库、伤害跳字运行时与 PBR/NPR 渲染模板（第 4 批）

本批新增两个引擎级二方库与两个独立模板项目，全部纯 Wang、无 GPU/FFI、带默认资源 `src/resources/` 与独立测试夹具 `tests/resources/`：

| 项目 | 仓库 | 类型 | 测试 |
| --- | --- | --- | --- |
| `BlackEngine-PBR` | https://github.com/neko233-com/BlackEngine-PBR | 引擎库（PBR BRDF/材质/色调映射） | 6 用例（VM+native） |
| `BlackEngine-BattleNumber` | https://github.com/neko233-com/BlackEngine-BattleNumber | 引擎库（伤害跳字运行时） | 5 用例（VM+native） |
| `BlackEngine-template-PBR` | https://github.com/neko233-com/BlackEngine-template-PBR | 渲染模板（软光追 PBR） | 5 用例（VM+native） |
| `BlackEngine-template-NPR` | https://github.com/neko233-com/BlackEngine-template-NPR | 渲染模板（二次元 cel/NPR） | 5 用例（VM+native） |

- `BlackEngine-PBR`：Cook-Torrance（GGX/Smith/Schlick）、金属/电介质 F0、多方向光 + 半球环境光 + 自发光、ACES/Reinhard、sRGB 互转、JSON 材质校验（复用 `wjson`）。
- `BlackEngine-BattleNumber`：样式表、数值/自定义文本生成、同单位同层窗口合并、暴击升级缩放、显式欧拉运动、弹跳/淡入淡出曲线、过期回收、事件队列、JSON 配置校验（复用 `wjson`）。
- `BlackEngine-template-PBR`：自包含纯 Wang 解析式 ray-sphere/ray-plane 软光追模板，`wang run src/main.wang` 输出 `build/shots/pbr-yaw-a.png` / `pbr-yaw-b.png`，含确定性帧哈希与 PNG 校验。
- `BlackEngine-template-NPR`：二次元 cel 渲染模板，3/4 级 toon 色阶、rim/阶梯高光/自发光、天穹+星点、对象 ID 剪影描边；`wang run src/main.wang` 输出 `build/shots/npr-yaw-a.png` / `npr-yaw-b.png`。

Vendoring 到 `packages/blackengine-{pbr,battlenumber,template-pbr,template-npr}`，双语 README（`README.md` + `README-CN.md`）。根 `tests/SharedLibraries.test.wang` 新增 `pbr_battlenumber_templates_work_together` 并扩展 `vendored_resources_and_fixtures_validate`，根测试 VM 13/13、native 13/13 通过。

### 追加：`BlackEngine-template-CardBattle`（3D 翻牌卡牌战斗模板）

| 项目 | 仓库 | 类型 | 测试 |
| --- | --- | --- | --- |
| `BlackEngine-template-CardBattle` | https://github.com/neko233-com/BlackEngine-template-CardBattle | 渲染模板（3D 三路卡牌战场 / 翻牌） | 8 用例（VM+native） |

- 纯 Wang 软件 3D 渲染：透视相机、三路战线、定向卡牌薄盒射线求交、真实厚度卡边（翻牌中段可见）、圆角裁切、地面软阴影、发光战线与单格棋盘。
- 程序化卡面/卡背：稀有度边框（普通/稀有/史诗/传说）、全息镭射条带与视角光泽、费用/战力圆珠与 3x5 数字点阵、名称铭牌、四芒星卡背徽记。
- 资源：`src/resources/{manifest.json,default-scene.txt}`（3 战线 9 张牌，含翻牌主卡与卡背手牌）；`tests/resources/sample-scene.txt`（翡翠主题 4 张牌夹具）。
- `wang run src/main.wang` 输出 `build/shots/cardbattle-flip-a.png` / `cardbattle-flip-b.png`（160x120，确定性哈希）。
- Vendoring 到 `packages/blackengine-template-cardbattle`，根 `tests/SharedLibraries.test.wang` 新增 `cardbattle_template_flip_and_back_work` 与资源断言；根测试 VM 14/14、native 14/14 通过。

#### `BlackEngine-template-CardBattle` v0.2.0：多风格卡面/卡背

- 每张牌新增 `style` 字段（scene 行：`card name cost power x y z yaw owner rarity style art_r art_g art_b`），4 种正反面风格：`0 cosmic`（能量射线/菱形徽记/全息）、`1 anime`（粉彩赛璐璐头像/大眼腮红/爱心卡背）、`2 pixel`（8-bit 爱心像素网格/扫描线/块状边框）、`3 gilded`（象牙金雕花/拱窗/手绘日月徽章/卷轴铭牌/罗盘卡背）。
- 默认场景一帧同时展示 cosmic 翻牌主卡、anime 手牌、pixel 场牌/卡背、gilded 场牌；资源与夹具已更新，VM/native 5 用例全过；根测试 VM 14/14、native 14/14 通过。

#### `BlackEngine-template-CardBattle` v0.3.0：蜘蛛侠风格卡牌 + 蛛丝绑定效果

- `style 2` 由 pixel 改为 `spider`：正面红蓝蛛丝战衣、黑色放射蛛网面罩、白色斜切大眼、漫画网点半调背景与黑底红蓝铭牌；背面红底放射蛛网 + 白色蜘蛛徽记 + 蓝钻纹带 + 白色角星。
- 场景新增 `silk ax ay az bx by bz sag thickness kind`，在卡牌与地面之上绘制 3D 蛛丝（垂坠曲线 + 发光核心 + 锚点结），支持 4 种效果：`0 thread`（单丝）、`1 twin cinch`（双股束带）、`2 twist lash`（绞纹抽绳）、`3 beaded barb`（串珠倒刺）。
- 默认场景 12 根蛛丝绑定中央翻牌与相邻卡/战场；夹具 4 根蛛丝各覆盖一种 kind。`Stats`/`DemoReport` 新增 `silkPixels`、`silkCurves`、`silkKnots`。
- 测试验证：4 种 kind 画面两两不同、线宽与 sag 响应、锚点/曲线中点投影像素亮度、蜘蛛正反面红白特征像素、无蛛丝时 silkPixels=0 且哈希变化；VM/native 6 用例与根测试 VM/native 14/14 全过；标签 `v0.3.0` 与 GitHub Release 已发布。

#### `BlackEngine-template-CardBattle` v0.4.0：像素/卡包风格、边框氛围、单路/全局特效、3D 抽卡与开卡动画

- 恢复 `style 4 = pixel`（像素卡面/卡背）并新增 `style 5 = booster`（卡包正背包装）；默认场景扩至 13 张牌覆盖全部 6 种风格。
- 每张卡新增 `aura` 字段（`0 none / 1 ember / 2 frost / 3 toxic / 4 radiant`）实现 4 种边框氛围特效，`Stats.auraPixels` 统计。
- 场景新增 `lane_fx <lane> <kind> <phase>`（5 种单路打出特效：nova / lightning / flame / vortex / heal）与 `global_fx <kind> <phase>`（5 种全局特效：aurora / storm / shockwave / golden rays / void nebula），新增 `bad_lane_fx` / `bad_global_fx` 解析错误码。
- 新增 `select <idx> <lift> <yawDelta>` 3D 交互姿态：选中卡抬起偏转 + 脉动边框 + 地面光环/浮尘，`Stats.selectPixels` 统计；越界 `bad_select`。
- 新增 `src/Anim.wang`（`DrawFrame` 抽卡飞行翻面、`PackFrame` 卡包两半裂开 + 5 卡扇形飞出翻面 + 光柱爆闪、`InteractFrame` 选中交互）与 `src/Showcase.wang`（保存 7 张展示帧到 `build/shots/`）。
- 测试：模板 3 个文件 8 用例 VM/native 全过；根测试 `cardbattle_template_flip_and_back_work` 与资源断言同步升级，VM/native 全量通过；标签 `v0.4.0` 与 GitHub Release 已发布。
