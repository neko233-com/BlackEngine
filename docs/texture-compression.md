# 纹理压缩

实现：`src/core/texture_bc.wang`（BC1 编解码）+ `src/assets/texture.wang`（AssetManager 接线）。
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

- `core/texture.wang`: `Texture { w, h, data }`（BC1 字节）+ 最近邻采样、repeat 环绕。
- `scene.Material.texture`: 材质携带纹理；`mat_solid` 为 `texture_none()`，`mat_textured(color, tex)` 显式挂纹理。
- `render/raster.wang`: 新增 `draw_triangle_textured`；u/v 从 `Mesh.uvs` 取、按 1/w 透视校正插值，片元阶段采样纹理替代 albedo，再乘光照亮度。原 `draw_triangle` / `draw_triangle_shadow` 签名不变（内部委托空纹理）。
- 未做：mipmap、双线性、各向异性、GPU 采样器；每像素解码所在 BC1 块，正确优先。

## 6. AssetManager 接线

- `TextureStore` = `AssetManager` + 纹理表。
- 同一路径两次加载：1 个纹理条目、refs=2、disk_reads=1（路径缓存）。
- 全部释放后再加载：disk_reads 递增，但压缩数据仍缓存复用。
- `tex_swap`：原地替换压缩像素，路径/handle/refcount 不变——运行时换图的入口。

## 6. 验收

| 项 | 状态 | 证据 |
|---|---|---|
| BC1 编解码 + 已知块向量 | done | `tests/texture_bc.test.wang` 7/7 |
| 往返误差界 + 奇尺寸 + 确定性 | done | 同上 |
| 纹理 asset 路径缓存 / 引用计数 / 换图 | done | `tests/texture_asset.test.wang` 5/5 |
| 解释器 + native AOT | done | 两个文件均 `--native` 通过 |
| BC1 透明/alpha 编码 | partial | 解码支持索引 3 透明；编码器只出不透明模式 |
| BC7 / ASTC / ETC2 编码器 | planned | — |
| 软件光栅采样（UV 插值 + repeat） | done | `texture_sample` 3/3、`render_texture` 2/2，解释器 + native；`build/shots/texture-demo.png` 57788 B，PNG 签名有效 |
| mipmap / 双线性 / GPU 采样器 | planned | 当前最近邻、每像素解码块 |

## 7. 边界

- 编码器是包围盒 + 最近色，不是误差最小化搜索（BC1 质量上限的常见做法是端点细化；留待后续）。
- `tex_load` 假定调用方给的是真实存在的图像；缺失路径的错误语义仍由 AssetManager 的 loader 边界负责。
