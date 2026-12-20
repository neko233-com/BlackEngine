# Visual verification — tools/VisualVerify.wang

统一、可复跑的"视觉验收"工具：读取 `build/shots` 已落盘的 PNG，逐项判定存在性、PNG 合法性、尺寸、非黑与帧指纹，输出确定性文本报告。不重复渲染任何已有功能。

Windows 新检出时用 `pwsh -NoProfile -File scripts/prepare-shots.ps1` 补齐独立样例图，加 `-Force` 重新生成。完整门禁 `pwsh -NoProfile -File scripts/test.ps1 -RequireNativeCoverage -VerifyDemoShots` 先运行双端套件，再生成独立样例并核验 12 张截图。独立样例不替代安装后的 GPU 验证，后者见 [Player](players.md)。

## 已验证：工具证明什么

| 检查 | 失败表现 |
|---|---|
| 文件存在且可读 | `error=missing file`，bytes/w/h/hash/nonblack 全 0 |
| PNG 签名 `89504e470d0a1a0a`（含要求的 `89504e47`） | `error=bad PNG signature` |
| IHDR 存在、宽高 >0 且 ≤8192、宽高 ≥ 期望最小尺寸 | `missing IHDR` / `bad IHDR size` / `below minimum size` |
| 8-bit RGB（bit depth 8, color type 2） | `expected 8-bit RGB PNG` |
| 文件大小 57..67108864 字节 | `implausible file size` |
| IDAT/IEND 完整、zlib stored 块、filter-0 行解码 | 对应明确 error |
| 解码后 `image.frame_hash` 复现、非黑像素 >0 | `frame_hash mismatch` / `all-black frame` |

- `expect_hash=0`：只要求非黑；非 0：要求精确帧指纹（含负值）。
- 缺失文件是硬性 FAIL，不跳过、不静默降级。
- 无墙钟、无随机、无全局可变状态；路径全部由调用方显式给出（清单项自带 path）。
- 报告是纯字符串；`report_is_reproducible` 断言两次运行字节一致。

## 两种模式

- `verify(specs)`：全解码（签名+头+像素+hash+非黑）。
- `verify_headers(specs)`：快速模式（签名+头+尺寸+字节数），`nonblack=-1` 表示"本模式不解码"。用于大清单存在性验收，避免解释器下 640×360 的 O(pixels) 解码。
- `report_text(report)` 返回确定性文本；`write_report(report, path)` 按显式路径落盘（未调用则不产生文件）。

## 干净检出验证

`pwsh -NoProfile -File ./tools/be.ps1 test` 在隔离目录执行。验证器单测使用 `tests/fixtures/visual` 下的三张 64 × 48 参考图，校验像素和预期哈希。解释器套件还会重新渲染这三张图，脚本逐一比对 SHA-256。缺失或内容变化都会导致失败。

旧版演示的 12 图验收有独立入口 `pwsh -NoProfile -File ./tools/be.ps1 verify-shots`。它读取工作区 `build/shots` 中已有的演示产物并输出逐项报告，缺图时以非零状态退出。仓库不附带所有演示图。桌面 Studio 使用单独的 GDI+ 截图流程，详见 [Studio](studio.md)。

## 默认演示清单（12 项）

engine-frame 64×48、urp-full 64×48、urp-minimum 64×48、cube 640×360、cube-interp 200×150、ui 640×360、editor 640×360、editor_ui 320×180、mario-1-prejump / mario-2-airborne / mario-3-final 480×270、platform-soft 128×96。

前三项的精确 `frame_hash` 在解释器与 native 下均复现（测试断言 `hash == expect_hash`）；platform-soft 的精确 hash 仅在 native 实测过，解释器下未逐项复现；其余文件 `expect_hash=0`（只要求非黑）。

## 当前透视基准（2026-12-12）

旧路径只平移顶点并丢掉 Z，偏移相机下场景像素为零，叠上 UI 后却能通过非黑检查。新路径使用真实相机。分别在空的 native、interp 工作目录运行 engine_frame 和 urp_pipeline 测试，再对三份同名 PNG 做 SHA-256 比对。两端均逐字节相同后，才更新前两项期望值；不放宽精确断言。

| 64×48 PNG | frame_hash | 文件 SHA-256 前 16 位 |
|---|---:|---|
| engine-frame | 3367277459351903 | 5D89D504B93A50F4 |
| urp-full | -4619564467206959 | 4073C86AE01FCC0A |
| urp-minimum | 3721466005051650 | 0485671DB59FC46F |

另在 Windows x64 运行 `pwsh -NoProfile -File scripts/verify-native-frame.ps1`。该脚本在两个新的独立目录渲染玩家场景，比较原生程序和解释器的 PNG、stdout、stderr，校验尺寸、颜色和场景覆盖。无 Vulkan 设备直接失败。RTX 5070 Ti 实测 160×96，场景 4085 像素、最终 522 色，帧指纹 `8287317207220338`。这是离屏探针，不是性能测试，也不是 WGL 安装包截图。

## 旧正交路径历史记录（2026-12-11）

```
wang check src/tools/VisualVerify.wang
ok: 4 module(s), 92 function(s), 9 struct(s)
```

native 全绿：

```
wang test tests/VisualVerify.test.wang -j 1 --native -v
OK engine-frame   bytes=9332  w=64 h=48   hash=6260470129440224  nonblack=3072  expect_hash=6260470129440224
OK urp-full      bytes=9332  w=64 h=48   hash=6707070438384402  nonblack=3072  expect_hash=6707070438384402
OK urp-minimum   bytes=9332  w=64 h=48   hash=3721466005051650  nonblack=72    expect_hash=3721466005051650
OK platform-soft bytes=37028 w=128 h=96  hash=-79807712377465   nonblack=12288 (native 探针实测)
FAIL readme      bytes=9922  error=bad PNG signature
FAIL ghost       bytes=0     error=missing file
visual-verify v1 / items=12 pass=12 fail=0 all_ok=true   （默认清单快速头检查）
native: 7 passed, 0 failed, 0 unsupported, 1 file(s)
```

解释器全绿：

```
wang test tests/VisualVerify.test.wang -j 1 -v
OK engine-frame  bytes=9332 w=64 h=48 hash=6260470129440224 nonblack=3072 expect_hash=6260470129440224
OK urp-full     bytes=9332 w=64 h=48 hash=6707070438384402 nonblack=3072 expect_hash=6707070438384402
OK urp-minimum  bytes=9332 w=64 h=48 hash=3721466005051650 nonblack=72   expect_hash=3721466005051650
visual-verify v1 / items=12 pass=12 fail=0 all_ok=true   （默认清单快速头检查）
result: 7 passed, 0 skipped, 0 failed, 7 total
```

## 未验证 / 边界

- **像素内容正确性（颜色/构图/镜头是否正确）：未验证。** 工具只证明存在、结构合法、非黑、可复现；仍须肉眼看图或参考帧比对。
- **`ImageIo.LoadPng` / `LoadPngImage`：已实现并双端验证（8-bit RGBA/RGB 等）。** `src/core/ImageIo.wang` 优先走内置 `png_compressed.decode_rgba8`（type 6 RGBA，带预算）；遇到 `unsupported_format` 时回退纯 Wang `src/core/PngDecode.wang`（非隔行 8-bit color type 0/2/3/4/6，逐块 CRC32、zlib inflate、5 种扫描行滤波、输出/工作量预算，PLTE 调色板；不处理 tRNS/16-bit/隔行）。`tests/PngLoad.test.wang` 14/14（解释器 + native AOT）：stored/压缩 RGBA 往返、RGB type-2（SavePng 产物）解码、坏 CRC/超预算/截断/缺失/负预算显式拒绝、`LoadPngImage` RGB 转换。**限制**：16-bit/隔行 PNG `unsupported_format`；tRNS 透明色不参与合成；alpha 直通丢弃、不做白底合成；不上传 GPU、不做 gamma/色彩管理。
- **验证器私有解码**（非 ImageIo.LoadPng）：非 stored-DEFLATE / 非零 filter 的 PNG 未验证；工具返回明确 FAIL，不伪装通过。`ImageIo.LoadPng` 路径支持真实 DEFLATE；内置路径限 RGBA8 type 6（全部行滤波），回退 `PngDecode` 支持 8-bit 非隔行 type 0/2/3/4/6 与 5 种行滤波。
- 默认清单中大图（cube/ui/editor/mario×3）的全解码 hash 与非黑：未验证（`expect_hash=0`，测试只做头检查；解释器下全解码 640×360 太慢）。
- platform-soft 的精确 hash 在解释器下逐项复现：未验证（最终测试为小图集，排除 128×96；native 探针已实测）。
- `write_report` 未调用，未实际落盘任何报告文件；报告由 `report_text` 在测试中以 stdout 打印证明。
