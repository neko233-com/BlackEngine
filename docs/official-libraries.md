# 官方 Wang 库（BlackEngine vendoring）

BlackEngine 以纯源码 vendoring 方式接入 `github.com/neko233-com` 官方库，不引入外部运行时或 C 依赖；每个官方库都保留自身 README、`wang.toml` 与上游测试，包内测试 VM + native（Cranelift AOT）双模式通过。

| 库 | 版本 / commit | 用途 | 接入点 |
| --- | --- | --- | --- |
| `packages/wang-lz4` | v0.1.0 `7467c07` | 纯 Wang LZ4 raw block 压缩/解压（严格边界、输出上限） | `src/tools/Lz4Codec.wang`、`be` 离线工具链 |
| `packages/wang-protobuf` | v0.1.0 `49bb117` | Protocol Buffers proto3 wire 编解码（varint/zigzag/fixed/packed/未知字段跳过） | 待网络协议层使用 |
| `packages/wang-crypto` | v0.1.0 `621229c` | AES-128/192/256 ECB/CBC/CTR + PKCS#7、HKDF-SHA256、常量时间 hex 比较 | 待存档/网络加密层使用 |
| `packages/wang-mongo` | v0.1.0 `b7e35f6` | BSON 编解码 + MongoDB OP_MSG 明文 TCP 客户端（Ping/Hello/Insert/Find/Count/DeleteOne） | 待服务端工具/运营工具使用 |
| `packages/wang-tiled` | v0.1.0 `2979950` | Tiled JSON 地图加载（tilelayer/objectgroup/GID/对象） | 待 2D 关卡导入 |
| `packages/wang-obj` | v0.1.0 `063d15a` | Wavefront OBJ 解析（v/vt/vn/f、负索引、三角化、包围盒） | 待模型导入兜底 |
| `packages/wang-gltf` | v0.3.0 `9fb5739` | glTF 2.0 / GLB 解析与 buffer 处理 | `src/tools/GltfInspect.wang`、`be asset gltf` |
| `packages/wang-aseprite` | v0.3.0 `afe7753` | `.aseprite` 解析（帧/图层/cel/tag/palette/slice/tilemap）与 RGBA 合成 | `AsepriteImport`、编辑器 `.aseprite` 预览 |
| `packages/touch-framework` | v0.1.0 `d4f8465` | 纯 Wang 确定性多点触控（Tap/Double Tap/Long Press/Swipe/Drag/Pinch/Rotate、固定/浮动摇杆、命中区域优先级） | 8 平台模块技能默认引用；VM/native 8/8 |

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
