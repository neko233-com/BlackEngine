# Visual verification — visual_verify / visual_check / visual_gallery

统一的离线"视觉验收"：无窗口、无 GPU、无输入捕获、无墙钟、无随机。全套只跑软件路径和 `build/shots` 已落盘的 PNG，可在前台正常用电脑 / 用 UU 远程时运行。

- `src/tools/visual_verify.wang` — 清单与校验库（`default_manifest` 12 项 / `full_manifest` 34 项，`verify` 全解码，`verify_headers` 快速模式）。
- `src/tools/visual_check.wang` — CLI：`--manifest full|default [--decode] [--out report.txt]`，失败退出码 1。
- `src/tools/visual_gallery.wang` — 7 张 320×180 子系统画廊（纯 Wang，native 1.7 s 写完）。
- `tools/visual-gallery.ps1` — 一键补齐样例 → 渲染画廊 → 原生跑 8 个出图测试 → 全清单解码验收并落盘 `build/shots/visual-report.txt` → 生成 34 格联系表 `build/visual-contact-sheet.png`。
- `tools/visual-contact-sheet.ps1` — 从报告生成单张 PNG 联系表（6 列，逐格缩略图 + 名称 + FAIL 红字），供人眼一次看全 34 张。
- `scripts/test.ps1` — 完整门禁在 native 套件之后自动调用上述画廊门（`-SkipVisual` 可跳过）。

```powershell
pwsh -NoProfile -File tools/visual-gallery.ps1            # 全部重渲染 + 34 项全解码验收 (~37 s)
pwsh -NoProfile -File tools/visual-gallery.ps1 -Force     # 连 prepare-shots 样例一起重建
pwsh -NoProfile -File tools/visual-gallery.ps1 -HeaderOnly # 只查签名/IHDR/尺寸
```

## 工具证明什么

| 检查 | 失败表现 |
|---|---|
| 文件存在且可读（`fs.read_byte_buf` 原始字节，无 hex 中转） | `error=missing file`，bytes/w/h/hash/nonblack 全 0 |
| PNG 签名 `89504e470d0a1a0a` | `error=bad PNG signature` |
| IHDR 存在、宽高 1..8192 且 ≥ 清单最小尺寸 | `missing IHDR` / `bad IHDR size` / `below minimum size` |
| 8-bit RGB（bit depth 8, color type 2） | `expected 8-bit RGB PNG` |
| 文件大小 57..67108864 字节 | `implausible file size` |
| chunk 长度合法、IDAT 收集、IEND 存在 | `malformed PNG chunk` / `missing IEND` / `no IDAT payload` |
| zlib header `78 01`、stored 块 `len + nlen == 65535`、长度足够 | `unsupported zlib header` / `short zlib payload` |
| 每行 filter byte == 0（png.wang 只写 filter-0） | `unsupported PNG row filter` |
| 解码后重算 `image.frame_hash`、统计非黑像素 | `frame_hash mismatch` / `all-black frame` |

- `expect_hash=0`：只要求非黑；非 0：要求精确帧指纹（可为负）。缺失文件是硬性 FAIL，不跳过。
- 报告纯字符串，无时间戳；同一批文件两次运行逐字节一致（已实测 SHA-256 相同）。
- 解码为全解码模式：清单 34 项含 640×360 / 480×270 大图，全部实际解码、算 hash、数非黑，不再只查 PNG 头。

## 清单

**default_manifest（12 项，测试内默认验收）**：engine-frame / urp-full / urp-minimum（64×48，精确 hash）、cube（640×360）、cube-interp（200×150）、ui / editor（640×360）、editor_ui（320×180）、mario-1-prejump / 2-airborne / 3-final（480×270）、platform-soft（128×96，native 精确 hash）。

**full_manifest（34 项 = 上列 12 + 22）**：

| 来源 | 截图 |
|---|---|
| frame_debugger / frame_anim / nature / physics_debug / spine_streamer / unity_chan_probe / engine_frame / urp_pipeline 测试 | frame-debugger-isolate 64×48；frameanim-0/1/2 16×12；nature-skybox / terrain 48×36、nature-frame 96×54；physics-debug 48×36；spine-streamer-idle/talk/wave 128×128；unitychan-idle/walk/victory 96×96 |
| `src/demo_texture.wang` | texture-demo 160×120（BC1 棋盘格贴图四边形） |
| `src/tools/visual_gallery.wang` | 下表 7 张 320×180 |

## 视觉画廊（2026-12-19 实测，native，全部 `nonblack=57600` 即无空像素）

| 面板 | 内容 | frame_hash |
|---|---|---:|
| gallery-post-volume | 程序化日落：左 RAW / 右经 bloom+tonemap+对比度+饱和度+暗角；`bright_px=1992` | -515763336109952 |
| gallery-camera-stack | 全屏世界 + 右上雷达画中画 + 右下状态画中画；`order=0,1,2 drawn=3` | 3519184747780769 |
| gallery-sprite-lighting | 砖洞 74 精灵 + 3 盏点光（暖篝火 / 冷青水晶 / 暖补光）+ 月方向光；`lit=41018` | 7857837554022092 |
| gallery-dynamic-gi | 80×45 探针 40 次反弹，暖/青/绿三光源落在地下城砖面，4× 最近邻放大；`lit=592 probes=3600` | 4294303901770259 |
| gallery-virtual-geometry | 同一 13 簇层级在 NEAR/MID/FAR 三个误差阈值下选出 sel 1 / 5 / 13 | 945152967652345 |
| gallery-particles | 400 池单发射器 52 帧喷泉（重力 -45、drag 0.5），单次 batch 调用；`active=183 calls=1` | 3740651823911024 |
| gallery-tilemap-trail | 20×11 双层 tilemap + 30 点发光拖尾 + 文字，全部折进同一次 UI batch flush；`tiles=53 trail=30 calls=1` | -4103988130451630 |

人工目检（2026-12-19）：7 张画廊全部看过——分屏/画中画遮挡关系、火光冷光渐变、GI 三处光晕、三级 LOD 框选数量、喷泉粒子色变、tilemap 分层与拖尾弧线均与预期一致；无错位、无全黑、无重叠文字。其余历史截图同批复核存在与 hash 互异。

## 2026-12-19 性能与改动

- 旧实现把 PNG 经 `fs.read_bytes` hex 字符串再 `Substr` 逐字符转回字节；34 项全解码在 native 跑 >3 分钟仍未结束（已终止）。
- 改为 `fs.read_byte_buf` 原始字节 + 直接下标解析（`src/tools/visual_verify.wang`），同一 34 项全解码（含 4 张 640×360、3 张 480×270）实测 **2.26 s**，34/34 pass。
- `tests/visual_verify.test.wang` 新增 `full_manifest_is_unique`（34 项、7 张画廊、名称/路径不重复）；原有 7 项测试保持通过（interpreter 与 native）。

实测输出节选（`build/shots/visual-report.txt`）：

```
visual-verify v1
items=34 pass=34 fail=0 all_ok=true
OK engine-frame ... hash=3367277459351903 nonblack=3072 expect_hash=3367277459351903
OK urp-minimum ... hash=3721466005051650 nonblack=72 expect_hash=3721466005051650
OK cube ... hash=-1883907129072982 nonblack=230400
OK gallery-post-volume ... hash=-515763336109952 nonblack=57600
...
```

## 当前透视基准（2026-12-12）

旧路径只平移顶点并丢掉 Z，偏移相机下场景像素为零，叠上 UI 后却能通过非黑检查。新路径使用真实相机。分别在空的 native、interp 工作目录运行 engine_frame 和 urp_pipeline 测试，再对三份同名 PNG 做 SHA-256 比对。两端均逐字节相同后，才更新前两项期望值；不放宽精确断言。

| 64×48 PNG | frame_hash | 文件 SHA-256 前 16 位 |
|---|---:|---|
| engine-frame | 3367277459351903 | 5D89D504B93A50F4 |
| urp-full | -4619564467206959 | 4073C86AE01FCC0A |
| urp-minimum | 3721466005051650 | 0485671DB59FC46F |

另在 Windows x64 运行 `pwsh -NoProfile -File scripts/verify-native-frame.ps1`：两个独立目录渲染玩家场景，比较原生与解释器的 PNG、stdout、stderr。RTX 5070 Ti 实测 160×96，场景 4085 像素、最终 522 色，帧指纹 `8287317207220338`。离屏探针，不是性能测试。

## 历史记录（2026-12-11/12，旧 hex 解码器）

```
wang check src/tools/visual_verify.wang   -> ok (2026-12-19: 4 module(s), 90 function(s), 8 struct(s))
wang test tests/visual_verify.test.wang -j 1 --native -> native: 7 passed, 0 failed (旧 7 项)
```

## 未验证 / 边界

- **像素审美/构图正确性**只能靠人眼与上面的目检记录；工具证明的是结构、尺寸、非黑、帧指纹可复现。
- **解释器下 34 项全解码**：未跑；解释器只在默认 12 项头检查 + 3 张小图全解码上测。全解码验收走 native（Windows x64）。
- 非 stored-DEFLATE / 非零 filter 的 PNG：不支持，明确 FAIL；`image_io.load_png` 不存在，不依赖。
- 兄弟 demo 仓（`demos/BlackEngine-Demo2D` 的 demo2d-start/mid/hit/end，`demos/BlackEngine-Demo3D` 的 demo3d-*）截图不计入引擎 34 项清单，由各 demo 仓自己的测试生成；`sprite_draw_demo.wang` 需要先 `tools/cook-font.ps1` 生成 `font/font.befont`，不在自动画廊内。
- 纹理压缩（BC1/BC7 编解码、ETC2/ASTC 解码）没有独立画廊图，靠单测已知向量/往返误差覆盖。