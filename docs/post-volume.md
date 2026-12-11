# post_volume — URP 风格后处理体积（纯 Wang）

文件：`src/render/post_volume.wang` / `tests/post_volume.test.wang`。未改 `post.wang`、`interface-lock.md` 或其他只读文件。新增 API 不修改冻结签名。

状态：`[implemented]`（软件路径）；GPU 路径未验证 / 未实现——本机 GPU 后端受平台矩阵阻塞，本车道只做 CPU 实现。Bloom 与 `post.wang` 的半径单模糊是近似关系，按报告 diff 处理，不声称逐位等价。

## 参数（整数定点，越界显式拒绝）

| 字段 | 范围 | 语义 |
|---|---|---|
| `brightness` | -128..128 | 8 位加法偏移 |
| `contrast` | 0..512 | 256 = 1.0 |
| `saturation` | 0..256 | 256 = 恒等，0 = 灰度 |
| `vignette_strength` | 0..256 | 256 = 外圈全黑 |
| `vignette_radius` | 0..256 | 256 = 不暗角（半对角线定点 256） |
| `bloom_threshold` | 0..255 | luma 阈值（54/183/19 over 256） |
| `bloom_strength` | 0..256 | 256 = 全量加回，0 = 关闭 bloom |
| `tonemap` | bool | 调用 `post.tonemap`（Reinhard 整数式） |

`volume_validate(p)` 返回 `""` 或明确错误（字段名、范围、实际值）。`volume_render` 在任何像素写入前校验参数和 src/dst/scratch 尺寸；失败时 `dst` 不变。

## 管线与纯度

`volume_render(src, scratch, dst, p) -> VolumeStats`：先拷贝 src→dst，再 `bloom（阈值提取 + 3×3 可分盒模糊两次）→ tonemap → brightness/contrast → saturation → vignette`。SRC 不修改；scratch 两张图跨帧复用；无墙钟、无随机、无模块级可变全局；全整数内层（像素乘加 int64、除法截断）。

暗角用平方距离定点：`dn = d2 * 65536 / (cx²+cy²)`（cx=w/2、cy=h/2 乘 256 定点），`factor = 256 - strength*(dn-r²)/(65536-r²)`，通道乘 `factor/256`。无 sqrt、无浮点。

`volume_to_post(p)` 映射到冻结的 `post.PostSettings` 作为 CPU 参考基线；`volume_compare(a,b)` 给 `pixels/diff_pixels/avg_diff/max_diff`（逐通道绝对差）。

## 验证（本机实跑，2026-12-11）

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src/render/post_volume.wang
& $w check tests/post_volume.test.wang
& $w test tests/post_volume.test.wang -j 1 -v
& $w test tests/post_volume.test.wang -j 1 --native
```

- `check`：模块 `ok: 4 module(s), 53 function(s), 6 struct(s)`；测试 `ok: 5 module(s), 66 function(s), 6 struct(s)`。
- 解释器：`10 passed, 0 skipped, 0 failed, 10 total`。Native AOT：`native: 10 passed, 0 failed, 0 unsupported, 1 file(s)`。
- 逐像素数字（测试 `Io.Println` 原文）：
  - `identity: nonblack=63 hash=-7955582032204045`（8×8 渐变有 1 个纯黑像素）
  - `brightness: out=3299970 src=2642040 hash=363723598798515`（40,80,120 +10 → 50,90,130）
  - `saturation: gray=7631988 full=13132840`
  - `vignette: centre=199 corner=100 nonblack=81`；`vignette_noop: corner=13158600 hash=-8969328858109330`
  - `bloom: bright_px=1 nonblack=25 centre=16777215 near=1184274 far=0`
  - `baseline: avg_diff=0.13932291666666666 max_diff=1 diff_ch=107/768 nonblack=255 frame_hash=1737635773883833`（tonemap+vignette 与 `post.post_apply` CPU 基线：最大单通道差 1）
  - `post_volume determinism: nonblack=255 bright_px=125 hash1=734086106593899 hash2=734086106593899`
  - 7 个越界值逐条打印：`brightness ... 129` / `contrast ... 513` / `saturation ... 257` / `vignette_strength ... 257` / `vignette_radius ... 257` / `bloom_threshold ... 256` / `bloom_strength ... 257`，每次 `dst` 保持 (7,7,7)。
  - `scratch_reject: post_volume: scratch dimensions must match source`

## 限制

- `[partial]` Bloom：两次 3×3 盒模糊（半径约 2），不等于 `post.wang` 的单次半径 N 模糊；bloom-on 时只报告 diff，不要求逐位一致。
- 未提供 GPU 实现；`[blocked]` 原因：本机 GPU 后端受 §6 平台矩阵阻塞，且本车道只拥有软件模块。
- 输出为调用方复用 buffer（`volume_render`），不是每次新建 Image；这是刻意的零每帧分配设计。