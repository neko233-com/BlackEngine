# 纹理压缩

实现：`src/core/TextureBc.wang`（BC1 编解码）+ `src/assets/Texture.wang`（AssetManager 接线）。
状态口径见 `docs/unity-parity.md`。

## 1. 平台格式口径

| 平台 | 目标格式 | 状态 |
|---|---|---|
| Windows / PC | BC1（本轮）、BC7 | BC1 done；BC7 planned |
| Android | ASTC / ETC2 | planned |
| iOS / macOS | ASTC | planned |
| WebGPU | BC / ASTC 取决于宿主 | planned |

## 2. BC1（DXT1）

- 4×4 块，8 字节 = 0.5 B/px，相对 RGB8 的 3 B/px 压缩比 **6:1**（32×32 实测断言）。
- 两个 RGB565 端点（小端）+ 16 个 2-bit 索引（LSB = 左上像素）。
- `c0 > c1`：4 个不透明插值色；`c0 <= c1`：3 色 + 索引 3 透明黑。
- Wang 无位运算：RGB565 打包/解包与索引打包全部用除/模幂运算（`expand5/expand6` 做位复制等价的算术展开）。

编码器：每块按通道包围盒取端点 → 量化到 565 → 排序保证 `c0 >= c1`（不透明模式）→ 逐像素最近调色板索引。确定性，无墙钟/随机。

RGBA punchthrough（mode 3，二进制 alpha）：`EncodeBc1BlockRgba` / `EncodeBc1BlockRgbaThreshold` 输入 16 个 packed RGBA（`r*16777216+g*65536+b*256+a`）。alpha < 阈值（默认 `BC1_ALPHA_THRESHOLD = 128`，可显式传参）的 texel 存为索引 3，端点按不透明 texel 的通道包围盒取 565 并排成 `c0 <= c1` 三色调色板；不透明 texel 在索引 0..2 中取最近，不参与透明槽的 RGB 距离比较。全透明块端点 0、全索引 3。`DecodeBc1BlockRgba` 仅对透明模式（`c0 <= c1`）索引 3 输出 `(0,0,0,0)`，其余条目 alpha 255；不透明模式（`c0 > c1`）索引 3 是第四插值色，保持不透明。透明像素的 RGB 不做往返断言（契约上只要求 alpha==0）。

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

- `core/Texture.wang`: `Texture { w, h, format, data }` + 最近邻采样、repeat 环绕；`format` 为 `bc1`（8 B/块）或 `bc7`（16 B/块），采样按格式选解码器。
- `assets/Texture.wang`: `tex_load_as(..., "bc7")` 可把 BC7 块装进 TextureStore；`tex_decode`/`tex_swap` 跟随条目格式。
- `scene.Material.texture`: 材质携带纹理；`mat_solid` 为 `texture_none()`，`mat_textured(color, tex)` 显式挂纹理。
- `render/Raster.wang`: 新增 `draw_triangle_textured`；u/v 从 `Mesh.uvs` 取、按 1/w 透视校正插值，片元阶段采样纹理替代 albedo，再乘光照亮度。原 `draw_triangle` / `draw_triangle_shadow` 签名不变（内部委托空纹理）。
- 运行时 `Texture` 采样：最近邻 + repeat 环绕，只取 level 0；无双线性过滤、无 mip 级别选择，每像素解码所在压缩块，正确优先。
- mip 链现状（两处已落地，均不在 `Texture` 运行时采样路径上）：
  - `render/SpriteMips.wang`：图集精灵绑定期按足迹建 alpha 加权 box 降采样链到 1×1，`Choose` 按绘制尺寸选级别（`Billboard.wang` 接入）。
  - `assets/TexturePack.wang`：离线 KTX 1.0 烹饪输出全 mip 链到 1×1， premultiplied alpha 加权降采样（全透明块保持 `(0,0,0,0)`）。
- 未做：软件双线性 / 各向异性过滤；GPU 侧 mip 链与线性采样器（现有 Vulkan 采样器为 NEAREST、无 mips）。

## 6. BC7（mode 6）

- 单 subset RGBA 模式：7-bit mode 前缀 + 8 个 7-bit 端点分量（R0 R1 G0 G1 B0 B1 A0 A1）+ 每端点 1 个 p-bit + 16 个 4-bit 索引（锚点 texel 0 省掉最高位）= **128 bit = 16 字节**。
- 端点 8-bit 值 = 7-bit 值 × 2 + p-bit；4-bit 索引权重为官方 16 级表 `0,4,9,13,17,21,26,30,34,38,43,47,51,55,60,64`（分母 64），插值带 +32 舍入。
- 锚点约束：texel 0 的索引最高位被省略；编码器在锚点最优索引 > 7 时交换端点并把全部索引取补（`interp(e0,e1,w) == interp(e1,e0,64-w)`，数学等价）。
- 编码器：通道包围盒端点 → p-bit 按奇偶可表示误差选（p=0 精确偶数、p=1 精确奇数）→ 16 级最近索引。
- RGBA：`Bc7EncodeBlockRgba`/`Bc7DecodeBlockRgba` 编解码 RGBA mode 6（独立 alpha 端点）；`TexturePack` 对 BC7 非不透明输入输出 alpha 感知权重 mip（预乘 alpha 下采样，全透明块保持 (0,0,0,0)）。ASTC/ETC2 编码器当前仍仅不透明，收到非不透明 alpha 显式拒绝 `non_opaque_alpha`。

**外部校验**（不是自己验证自己）：用 MSVC 编译 bc7enc_rdo 的 `bc7decomp` 参考解码器为临时校验器，同一 block 两边解码逐像素比对：

```text
block: 40001e8097c9fe7f1042215442655486
bc7decomp: mode6_ok=1
pixel 0  -> (0,0,100)     Wang -> (0,0,100)
pixel 7  -> (79,79,100)   Wang -> (79,79,100)
pixel 15 -> (128,128,100) Wang -> (128,128,100)
```

该校验器只存在于临时目录，不入库（仓库禁止 C/C++）。

第二层校验走 GPU 硬件解码器：`draw_texture_probe_fmt(64, 48, 0, 145, data)` 把 Wang 编码的 BC7 块上传为 `VK_FORMAT_BC7_UNORM_BLOCK` 纹理并采样，四个象限回读与软件 `texture_sample` 逐位一致（`tests/GraphicsBackends.test.wang`）。硬件解码器与独立软件解码器同时一致，才算 BC7 编码可用。

## 7. ETC2

`src/core/TextureEtc2.wang`，64-bit 块 / 4×4 像素，解码覆盖 ETC1 基（individual / differential）+ ETC2 扩展 T / H / planar 三种模式。

- 位与像素顺序对齐参考实现 detex（bit i → x = i/4, y = i%4）。
- 无位运算：掩码统一用 2 的幂除法/取模。
- differential 溢出：参考实现判为无效；`etc2_block_valid` 镜像该判断，`etc2_decode_block` 做 clamp（已文档化的分歧）。
- 交叉验证：用 detex 的参考解码器对 **64×64 官方测试纹理** 的全部 256 个块逐像素对比（模式分布 individual 132 / h 27 / planar 84 / t 13），最终 **0 mismatch**。过程中修出两个真实移植错误：T/H 低半字节基色应按 `v*17` 展开；H 模式的四个 paint 条目是 `base1±d, base2±d`（不是 T 模式的布局）。
- 已知向量来自 detex 输出，写入 `tests/TextureEtc2.test.wang`（4 模式各取一块，断言像素 0/5/9/15）。
- 编码器已实现：每个 2×4 子块比较 individual（4-bit 基色 ×17）与 differential（5-bit 基色 + 3-bit 有符号差）两种基色，并对 8 张 modifier 表逐一搜索最优选择子；flip 两种布局按解码误差择优。
- 编码验收：32×32 渐变 MAE = 6.62；编码块全部为合法 ETC2 块；64 个编码块交给 detex 解码与 Wang 解码逐像素一致（0 mismatch）；双跑字节一致。

## 8. ASTC

`src/core/TextureAstc.wang`：128-bit 块。

| 能力 | 状态 |
|---|---|
| void-extent（常量色）解码 / 编码 | done |
| 2D 有效性（bit 9 = LDR、bit 10..11 保留位 = 1、坐标字段全 1） | done |
| 16-bit 颜色字段直接按字节读写（避免有符号 int64 溢出） | done |
| astcenc 双向交叉验证 | done：Wang 块被 astcenc 解码为 `(200,100,50)`；astcenc 压缩出的 void-extent 块被 Wang 解码为 `(200,100,50)` |
| block header 解析（权重网格维度 / dual-plane / 有效性） | done：与 `astcenc_get_block_info` 在 32×32 压缩渐变上 64/64 一致 |
| 权重反量化表（12 档 / 142 项） | done：与 astcenc `quant_to_unquant` 全量一致（`tests/TextureAstcWeights.test.wang`，解释器 + native） |
| 权重 ISE + 单 partition 权重解码 | done：ISE 51/51 与 astcenc 一致；128/128 个 4×4 权重网格块与 oracle 一致；bitcount 192/192。`tests/TextureAstc.test.wang` 11/11（解释器 + native） |
| plane2 权重 | done：8/8 dual 块与 `weight_values_plane2` 一致 |
| decimation infill | done：265/265 texel 与 oracle 一致（4x3 / 3x4 / 3x3 / 4x4，含 dual） |
| Texture / TextureStore 接线 | done：`texture_from_astc`、`tex_load_as(..., "astc")`、采样按 16 字节块 |
| 完整彩色解码（LDR 2D，含 partition / dual-plane） | done：13 张语料 × 64 块 = 832 块与 astcenc 解码逐像素一致（0 mismatch）；`texture_astc` 15/15，解释器 + native |
| 简单编码器 | done：单 partition/单 plane/4x4/RGBA 端点、min/max 端点、表反查；渐变 MAE 4.47（astcenc 0.042）；编码块 astcenc 全部合法且与 Wang 解码 0 mismatch |
| alpha 输出（RGBA） | done：`astc_decode_block_rgba`；alpha32 语料 0 mismatch |
| 错误块 | done：与 astcenc 实测错误色一致（不透明品红）；astcenc 另报 API 错误，Wang 宽松 |
| HDR profile（端点模式 2/3/7/11/14/15、LNS、FP16） | done：261 块 / 16704 words 与 astcenc 0 mismatch；`astc_decode_block_hdr16` / `_hdr`。`PRF_HDR_RGB_LDR_A` 与 HDR profile 内 LDR 端点模式仍 planned |
| Texture / TextureStore 接线 | planned：只支持常量块，接线会误导 |


`planned`。ASTC 有 100+ 种 block 模式与双平面权重，ETC2 有差分/单色/透明等模式；两者都需要与 BC7 同样的「官方位布局 + 外部解码器交叉校验」流程，且本机暂无对应校验器。未实现，不写成支持。

## 9. AssetManager 接线

- `TextureStore` = `AssetManager` + 纹理表。
- 同一路径两次加载：1 个纹理条目、refs=2、disk_reads=1（路径缓存）。
- 全部释放后再加载：disk_reads 递增，但压缩数据仍缓存复用。
- `tex_swap`：原地替换压缩像素，路径/handle/refcount 不变——运行时换图的入口。

## 6. 验收

| 项 | 状态 | 证据 |
|---|---|---|
| BC1 编解码 + 已知块向量 | done | `tests/TextureBc.test.wang` 13/13 |
| 往返误差界 + 奇尺寸 + 确定性 | done | 同上 |
| 纹理 asset 路径缓存 / 引用计数 / 换图 | done | `tests/TextureAsset.test.wang` 11/11 |
| 解释器 + native AOT | done | 相关文件均 `--native` 通过 |
| BC1 透明/alpha 编码（punchthrough mode 3） | done | `tests/TextureBc.test.wang` 13/13（全不透明/全透明/混合块、阈值边界、双色调 alpha 分类、双跑确定），解释器 + native；不透明块继续走原包围盒编码器不回退 |
| BC7 mode 6 编解码（RGB + RGBA alpha） | done | `tests/TextureBc7.test.wang` 8/8（含 RGBA 参考向量、alpha 梯度），解释器 + native；已知 RGB 向量经 bc7decomp 与 GPU 硬件 BC7 解码器双重校验 |
| BC7 / BC1 alpha 纹理烹饪 + alpha 加权 mip | done | `tests/TexturePack.test.wang` 10/10，解释器 + native；`TexturePack` BC7（连续 alpha）与 BC1（二进制 punchthrough）支持透明输入，ASTC/ETC2 仍拒绝非不透明 alpha |
| BC7 其余模式 / ASTC | planned | 需官方位布局 + 外部校验器；本轮未做 |
| ETC2 解码（全部 4 模式） | done | 与 detex 参考解码器 256 块逐像素一致；`texture_etc2` 4/4，解释器 + native |
| ETC2 编码（individual/differential + 表搜索） | done | 渐变 MAE 6.62；编码块经 detex 解码 64/64 一致；`texture_etc2` 6/6，解释器 + native |
| 软件光栅采样（UV 插值 + repeat，BC1/BC7） | done | `texture_sample` 7/7、`render_texture` 3/3（含 BC7 采样）、`texture_asset` 11/11，解释器 + native；`build/shots/texture-demo.png` 57788 B，PNG 签名有效 |
| mipmap（图集绑定期 + 离线烹饪链） | partial | `SpriteMips` 绑定期 alpha 加权链、`TexturePack` 离线全链到 1×1 已落地；`Texture` 运行时采样仍只取 level 0 |
| 软件双线性 / 各向异性 | planned | 当前软件路径最近邻，无过滤 |
| GPU mip 链 / 线性采样器 | planned/blocked | 现有 Vulkan 采样器 NEAREST、无 mips；未接入 GPU 端 mip 选择与线性过滤 |

## 7. 边界

- 编码器是包围盒 + 最近色，不是误差最小化搜索（BC1 质量上限的常见做法是端点细化；留待后续）。
- `tex_load` 假定调用方给的是真实存在的图像；缺失路径的错误语义仍由 AssetManager 的 loader 边界负责。
