# 纹理压缩

从 PNG 导出 KTX 请看[命令与平台限制](texture-pack.md)。软件编解码由 [BC1](../src/core/TextureBc.wang)、[BC7](../src/core/TextureBc7.wang)、[ASTC](../src/core/TextureAstc.wang) 和 [ETC2](../src/core/TextureEtc2.wang) 实现。[TexturePack](../src/assets/TexturePack.wang) 生成 mip 链和文件，[TextureStore](../src/assets/Texture.wang) 管理运行时引用。下文区分软件结果和真实 GPU 验收。

## 1. 平台格式口径

| 平台 | 目标格式 | 状态 |
|---|---|---|
| Windows / PC | BC1（DXT1）、BC7 | BC1 支持不透明与二值透明；BC7 全 8 模式解码 + mode 0–7 逐模式编码完成（`Bc7EncodeBlockBest` 保持 mode 5/6，新增 `Bc7EncodeBlockOptimalRgba`/`Bc7EncodeBlockOptimal` 全模式选优） |
| Android | ETC2 / EAC、ASTC | ETC2 4 模式解码 + 不透明/扩展 T/H/planar/individual/differential 编码完成；ETC2 RGBA8 EAC alpha 块编解码完成；ASTC 解码与单分区单平面 RGBA 多权重网格编码（4×4/4×3/3×4/4×2/2×4/3×3/2×3/3×2，9 配置）完成 |
| iOS / macOS | ASTC | 同上（ASTC 软件解码/编码与外部 oracle 交叉校验完成，真机 GPU 未验证） |
| WebGPU | BC / ASTC 取决于宿主 | 软件路径可用；宿主 GPU 采样未验证 |

## 2. BC1（DXT1）

- 4×4 块，8 字节 = 0.5 B/px，相对 RGB8 的 3 B/px 压缩比 **6:1**（32×32 实测断言）。
- 两个 RGB565 端点（小端）+ 16 个 2-bit 索引（LSB = 左上像素）。
- `c0 > c1`：4 个不透明插值色；`c0 <= c1`：3 色 + 索引 3 透明黑。
- Wang 无位运算：RGB565 打包/解包与索引打包全部用除/模幂运算（`expand5/expand6` 做位复制等价的算术展开）。

编码器：每块按通道包围盒取端点 → 量化到 565 → 排序保证 `c0 >= c1`（不透明模式）→ 逐像素最近调色板索引。确定性，无墙钟/随机。

### BC1 二值透明

`EncodeBc1BlockRgba` 接受 16 个按 `r*16777216+g*65536+b*256+a` 打包的像素。默认阈值为 128，`EncodeBc1BlockRgbaThreshold` 可以显式设置。全不透明块沿用原 RGB 编码器。只要有像素低于阈值，就仅根据其余像素拟合端点，按 `c0 <= c1` 排序，将透明像素编码为索引 3。其余像素从 0–2 中选择。全透明块的两个端点均为 0。

`DecodeBc1BlockRgba` 仅在 `c0 <= c1` 时将索引 3 解码为透明黑。若 `c0 > c1`，索引 3 是第四种不透明插值色。透明像素的原始 RGB 不保证保留。需要渐变透明度时选 BC7、ASTC 或 ETC2 EAC。

## 3. 已知向量（测试固定）

| 输入 | 字节 | 解码 |
|---|---|---|
| 16×纯红 `(255,0,0)` | `00 F8 00 F8 00 00 00 00` | 全红 |
| `FF FF 00 00 AA AA AA AA` | c0=白, c1=黑, 全索引 2 | 全 `(170,170,170)` |

## 4. 误差口径

- 565 量化本身有损：平面色 `(40,90,160)` 往返 MAE = 2.0（测试断言 ≤ 3.0）。
- 565 可精确表示的颜色（如白色）平面块往返 **MAE = 0**。
- 32×32 渐变往返 MAE 断言 < 8.0。
- 非 4 倍数尺寸（5×3）边缘钳制，尺寸保持，MAE 断言 < 20.0。

## 5. 软件光栅采样

- [TextureSample](../src/core/Texture.wang) 在第 0 级做最近邻采样与 repeat 环绕，每个像素解码所在的压缩块。支持 BC1、BC7、RGB ETC2 和 ASTC。软件路径未做双线性、各向异性或自动 mip 选级。
- [材质](../src/core/Scene.wang) 由 `MatTextured` 挂接纹理，`MatSolid` 使用空纹理。[DrawTriangleTextured](../src/render/Raster.wang) 对网格 UV 做透视校正，采样后应用光照。`TexLoadAs`、`TexDecode`、`TexSwap` 按条目格式处理压缩数据。
- [SpriteMips](../src/render/SpriteMips.wang) 在图集绑定时做 alpha 加权降采样到 1×1，精灵绘制时用 `Choose` 选级。离线 TexturePack 则把所有级写入 KTX。生成文件本身无法确认 GPU 的采样器或 mip 选择。


## 6. BC7（解码 mode 0–7，编码 mode 0–7）

`TextureBc7.wang` 的 `Bc7DecodeBlockRgba` / `Bc7DecodeBlock` 支持全部 8 个 BC7 模式（0–7），含单/多 partition、rotation bits、index selection bits、P-bits、共享端点与共享 P-bit 等官方布局；模式判定 `Bc7Mode`，`Bc7IsMode6` 保留兼容。表数据独立放在纯 Wang 的 `TextureBc7Tables.wang`。

**解码外部校验**：`tests/TextureBc7AllModesOracle.test.wang` 用离线编译器生成的 8 模式块（外部 `bc7_cli` oracle，临时目录生成，不入库）逐像素比对，VM 与 native 均 8/8；`tests/TextureBc7.test.wang` 10 项（含 mode 5 外部 oracle 向量、mode 5/6 编解码、best 选择与误差界）。

**编码**：`tests/TextureBc7Encoders.test.wang` 逐模式验证 `Bc7EncodeMode0Rgb`、`Bc7EncodeMode1Rgb`、`Bc7EncodeMode2Rgb`、`Bc7EncodeMode3Rgb`、`Bc7EncodeMode4Rgba`、`Bc7EncodeMode7Rgba`（连同既有 mode 5/6），每块均用自己的解码器与模式判定；六个新增模式输出另与外部 `bc7_cli` 解码逐像素比对一致，固定向量写入测试。
每种模式的前缀按读取顺序由对应数量的零位再跟一个 1 位组成。由此 mode 6 使用 7 位前缀。压缩块始终为 128 位。

| 模式 | 分区和端点 | 索引与编码入口 |
|---|---|---|
| 0 | 3 个子集、4 位分区号、每通道 4 位加独立 P 位 | 3 位索引，枚举 16 种分区 |
| 1 | 2 个子集、6 位分区号、6 位端点，每子集共享一个 P 位 | 3 位索引 |
| 2 | 3 个子集、6 位分区号、5 位端点，无 P 位 | 2 位索引 |
| 3 | 2 个子集、6 位分区号、7 位端点加独立 P 位 | 2 位索引 |
| 4 | 单子集，RGB 5 位、alpha 6 位 | 比较 4 种通道轮转及两种索引分配 |
| 5 | 单子集，RGB 7 位、alpha 8 位 | 独立 RGB/alpha 索引流，`Bc7EncodeMode5Rgba` |
| 6 | 单子集，RGBA 7 位加独立 P 位 | 4 位索引，默认 `Bc7EncodeBlockRgba` 和 `Bc7EncodeBlock` |
| 7 | 2 个子集、6 位分区号、RGBA 5 位加独立 P 位 | 2 位索引，`Bc7EncodeMode7Rgba` |

模式 6 用 `2 × 分量 + P` 还原 8 位端点。插值权重为 `0,4,9,13,17,21,26,30,34,38,43,47,51,55,60,64`，分母 64，加 32 后取整。锚点 0 只存 3 位索引。若其最优索引大于 7，交换端点并将全部索引取补。以下为既有 bc7decomp 对照记录。

```text
block: 40001e8097c9fe7f1042215442655486
bc7decomp: mode6_ok=1
pixel 0  -> (0,0,100)     Wang -> (0,0,100)
pixel 7  -> (79,79,100)   Wang -> (79,79,100)
pixel 15 -> (128,128,100) Wang -> (128,128,100)
```

- `Bc7EncodeBlockBestRgba` / `Bc7EncodeBlockBest` 保留既有契约：在 mode 5 与 mode 6 间按平方误差选优，mode 6 赢平局。`Bc7EncodeBlockOptimalRgba` / `Bc7EncodeBlockOptimal` 在全模式候选（mode 5/6/4/7，且仅不透明输入时加入 mode 0–3）中按解码平方误差选优，非不透明绝不静默丢 alpha；逐模式编码器仍可显式调用。
- `TexturePack` 对 BC7 非不透明输入保留 alpha（预乘 alpha 加权 mip，全透明块保持 `(0,0,0,0)`）。

边界：编码器只输出单块 16 字节 LDR 模式，不做多块率失真/码率控制；mode 0–3 按固定次序枚举分区，未实现多轮联合端点-索引优化。外部参考解码器（临时目录 `bc7_cli`）不入库（仓库禁止 C/C++）。

## 7. ETC2 / EAC

`src/core/TextureEtc2.wang`，64-bit 彩色块 / 4×4 像素，解码覆盖 ETC1 基（individual / differential）+ ETC2 扩展 T / H / planar 三种模式。

- 位与像素顺序对齐参考实现 detex（bit i → x = i/4, y = i%4）。
- 无位运算：掩码统一用 2 的幂除法/取模。
- differential 溢出：参考实现判为无效；`Etc2BlockValid` 镜像该判断，`Etc2DecodeBlock` 做 clamp（已文档化的分歧）。
- 交叉验证：detex 参考解码器对 64×64 官方测试纹理 256 块逐像素对比 0 mismatch；已知向量写入 `tests/TextureEtc2.test.wang`。
- 不透明编码 `Etc2EncodeBlock` / `Etc2EncodeImage`：每块在 individual / differential（两种 flip）与显式 `Etc2EncodeTBlock` / `Etc2EncodeHBlock` / `Etc2EncodePlanarBlock` 间按解码平方误差选优。T 模式 nibble 端点枚举 + 8 modifier 表，H 模式双 nibble 端点 + 距离表，Planar 模式逐通道最小二乘平面端点 + 局部坐标下降，随后用模式信号位覆写强制 T/H/planar 判定并打包 8 字节；32×32 渐变 MAE = 6.62，块合法，detex 解码 0 mismatch，双跑字节一致。
- **EAC alpha**：`Etc2DecodeAlphaBlock(bytes:List<int64>)->List<int64>` / `Etc2EncodeAlphaBlock(alpha:List<int64>)->List<int64>` 实现 8 字节 EAC 8-bit alpha 块（乘数 1..15、16 张 modifier 表搜索、确定性最低平方误差选表）。
- **RGBA8 ETC2_EAC**：`Etc2DecodeBlockRgba(bytes)->List<int64>` 读取 16 字节（前 8 字节 EAC alpha + 后 8 字节 ETC2 彩色块，布局 `GL_COMPRESSED_RGBA8_ETC2_EAC`）；`Etc2EncodeBlockRgba(px)->List<int64>` 输出 16 字节；`Etc2SizeRgba(w,h)` 为块数×16。
- 交叉验证：EAC 已知向量与外部 detex oracle 一致；H 模式 `b1` 的 `bit3` 权重修正为 `*8`；T/H/planar 编码块 `eb77888b275fc993` / `b507b3ba00ff1f1f` / `0808044a7c923a98` 与 detex 解码逐像素一致；`tests/TextureEtc2.test.wang` 11/11 VM + native 通过（已知向量、4 模式边界、EAC 向量、EAC 往返误差、RGBA 编解码与确定性、扩展模式编码与 oracle 向量）。
- **边界**：punch-through 编码（无透明色索引搜索）未实现；不透明彩色编码（含 T/H/planar 扩展模式）+ EAC alpha 解码/编码已完成。`TexturePack` 不透明 ETC2 写 `0x9274`（RGB8，8 B/块），非不透明写 `0x9278`（RGBA8_EAC，16 B/块，基础格式 `0x1908`），不再拒绝非不透明输入；非 4 倍数尺寸仍按块补齐。

## 8. ASTC

`src/core/TextureAstc.wang`：128-bit 块（`AstcBlockBytes() = 16`）。

| 能力 | 状态 |
|---|---|
| void-extent（常量色）编解码 | done：与 astcenc 双向交叉验证 |
| 2D 有效性、block header（权重网格/dual-plane） | done：与 `astcenc_get_block_info` 64/64 |
| 权重反量化 12 档 / ISE / 单 partition 权重 | done：与 astcenc 全量一致 |
| plane2 权重与 decimation infill | done：8/8 dual、265/265 texel oracle 一致 |
| 完整 LDR 2D 彩色解码（含 partition / dual-plane / RGBA） | done：13 张语料 × 64 块 = 832 块与 astcenc 逐像素 0 mismatch；`AstcDecodeBlockRgba` 覆盖 alpha32 |
| HDR profile（端点模式、LNS、FP16） | done：261 块 / 16704 words 与 astcenc 0 mismatch；`AstcDecodeBlockHdr16` / `AstcDecodeBlockHdr` |
| 单分区单平面 RGBA 编码 | done：farthest-pair 初始化 + 3 轮最小二乘 RGBA 端点拟合，权重网格拟合经精确 infill 算子反投影 + 6 轮归一化梯度，然后量化；`AstcEncodeBlockRgba(px)` 搜索 9 组网格/精度配置取最低平方误差，平块走精确 void-extent；`AstcEncodeBlock(px)` 保留不透明入口 |
| 可选权重网格 API | done：`AstcEncodeBlockGridRgba(px,wx,wy)` 指定网格（不合法返回空表），`AstcEncodeGridSupported(wx,wy)`；支持 4×4（16/24 权重电平）、4×3/3×4（24 电平）、4×2/2×4/3×3/2×3/3×2（32 电平）。每块写单 partition、单 plane、LDR 端点模式，`AstcHeader` 权重网格与权重位数一致 |
| 外部 oracle 校验 | done：9 配置中的合法网格块在 astcenc 5.0（softfloat `ASTCENC_ISA_NONE`）解码无警告；对 `GradientRgbaBlock` 的 2×4/2×3/3×3/3×2/3×4/4×2/4×3/4×4 编码块 astcenc 与 Wang 解码 16 像素逐字节一致，选定块 `bf8323d6…2c03` 写入测试 |
| `TexturePack` alpha | done：ASTC 非不透明输入保留 alpha，预乘 alpha 加权 mip；`tests/TextureAstc.test.wang` 27/27、`tests/TexturePack.test.wang` 12/12（VM + native） |
| 其他编码模式/权重网格 | 未实现：多 partition、dual-plane、权重网格 >4×4（如 4×5/5×5 受 96-bit 权重上限与搜索成本约束未纳入）、HDR / 3D / 体积 / `PRF_HDR_RGB_LDR_A` |

> ASTC LDR 2D 规范允许其他权重网格形状（如 4×5、5×5 的非最高量化档），但当前编码器只覆盖上表列出的 4×4 足迹内的合法网格；解码器已能读取全部合法块。

## 9. TexturePack / KTX

- `PackRgba(src,w,h,format)` 与 `PackBgra` 返回 `Packed{ok, reason, levels, data}`，接受 `bc1`、`bc7`、`astc`、`etc2`。宽高各为 1–8192，输入长度严格等于 `w*h*4`，非法输入不返回部分产物。
- BC1 输出 `0x83F1`（8 B/块，RGBA 二值透明）。BC7 与 ASTC 保留连续 alpha（16 B/块）。不透明 ETC2 使用 `0x9274`（RGB，8 B/块），其他 ETC2 使用 `0x9278`（RGBA8 EAC，16 B/块）。
- 所有格式均在压缩前按覆盖面积与预乘 alpha 进行加权降采样，一直生成到 1×1。对 BC1，每一级分别应用阈值。先生成 mip，再对每级量化，避免前一级的二值透明量化误差传到下一级。


## 10. AssetManager 接线

- `TextureStore` = `AssetManager` + 纹理表。
- 同一路径两次加载：1 个纹理条目、refs=2、disk_reads=1（路径缓存）。
- 全部释放后再加载：disk_reads 递增，但压缩数据仍缓存复用。
- `TexSwap`：原地替换压缩像素，路径/handle/refcount 不变——运行时换图的入口。

## 11. 验收

本轮 [TexturePack 单测](../tests/TexturePack.test.wang) 严格 VM 与 native 各通过 12 项。macOS M4 上另以 Release `889B1159` 对 CLI 做[五种布局的定向验证](texture-pack.md)。表中的其余编码器、外部参考解码器与软件采样为既有结果，本轮未重跑。

| 项 | 状态 | 证据 |
|---|---|---|
| BC1 编解码 + 已知块向量 | done | `tests/TextureBc.test.wang` 13/13，包括二值透明、阈值边界、混合块、确定性和奇数尺寸 |
| BC7 全 8 模式解码 oracle | done | `tests/TextureBc7AllModesOracle.test.wang` 8/8 VM + native |
| BC7 mode 5/6 编解码与 best 选优 | done | `tests/TextureBc7.test.wang` 10/10 VM + native |
| BC7 mode 0–4/7 逐模式编码 + 外部解码对照 | done | `tests/TextureBc7Encoders.test.wang` 2/2 VM + native（六模式向量与外部 oracle 一致、新增全模式选优断言） |
| ETC2 4 模式解码 + 不透明编码 | done | `tests/TextureEtc2.test.wang` 11/11 VM + native（detex 对照） |
| ETC2 扩展 T/H/planar 编码 | done | `tests/TextureEtc2.test.wang` 11/11 VM + native（dedicated 模式判定、往返误差与 detex oracle 向量） |
| ETC2 RGBA8 EAC alpha 块编解码 | done | `tests/TextureEtc2.test.wang` 11/11 VM + native（外部 detex oracle 逐像素一致） |
| ASTC 解码/编码/alpha/多网格与 oracle | done | `tests/TextureAstc.test.wang` 27/27 VM + native；astcenc 5.0 解码对照（8 单平面网格 / 9 配置） |
| 纹理烹饪（BC1/BC7/ASTC/ETC2 alpha、mip、KTX） | done | `tests/TexturePack.test.wang` 12/12 VM + native |
| 纹理 asset 路径缓存 / 引用计数 / 换图 | done | `tests/TextureAsset.test.wang` 11/11 |
| 软件光栅 UV 插值和环绕 | 历史通过 | `TextureSample` 7/7、`RenderTexture` 3/3，VM 和 native，`build/shots/texture-demo.png` 57788 B |
| BC7 mode 0–3/7 多轮联合优化、BC7 率失真 | 未实现 | — |
| ETC2 punch-through 编码 | 未实现 | — |
| ASTC 多 partition / dual-plane / HDR / 大权重网格编码 | 未实现 | — |
| 真机 GPU（Vulkan/Metal/D3D12/Android）采样读回 | 未验证 | 本轮仅测软件文件与字节布局 |
