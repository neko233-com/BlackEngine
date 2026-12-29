# AtlasPack —— 生产级多页图集合图

`src/ui/AtlasPack.wang` 是可选模块，不改 `src/ui/Atlas.wang` 的冻结契约（行式 shelf 打包仍可用于简单场景与旧测试）。AtlasPack 用 MaxRects + Best Short Side Fit 做确定性的多页矩形装箱，适合离线/运行时把散图或 Spine 附件尺寸表打成图集。

## 用法

```wang
import "src/ui/AtlasPack.wang" as pack;

const items: List<pack.PackItem> = List.New();
items.Push(new pack.PackItem { id: 1, w: 48, h: 12 });
items.Push(new pack.PackItem { id: 2, w: 32, h: 32 });

const opts = pack.PackOptionsNew(1024, 1024);   // padding=1, border=0, allowRotate=true, maxPages=1
const res = pack.Pack(items, opts);
if (res.ok) {
    const r = pack.PackFind(res, 1);
    const json = pack.PackToJson(res);
}
```

## 契约

| 符号 | 说明 |
| --- | --- |
| `PackOptionsNew(width, height)` | 默认 `padding=1, border=0, allowRotate=true, maxPages=1` |
| `Pack(items, opts)` | 返回 `PackResult`；校验失败 `ok=false` 且 `error` 给出原因 |
| `PackFind(res, id)` | 命中返回 `PackedRect`；未找到 `id=-1, page=-1` |
| `PackUtilization(res)` | `usedArea / capacityArea`，容量为 0 时 `0.0` |
| `PackToJson(res)` | 确定性 JSON 清单，可直接作为打包工具输出 |

### 坐标与尺寸

- 页面内区 = `width - 2*border` × `height - 2*border`，输出坐标已加回 `border`。
- `padding` 记在每个矩形右侧与下方：打包时按 `(w+padding, h+padding)` 占位，输出 `PackedRect.w/h` 仍是原始尺寸（旋转时交换）。
- `usedArea` 只计原始 `w*h`，`capacityArea = pageCount * width * height`。
- `rotated=true` 表示顺时针旋转 90°，此时 `w/h` 是旋转后的尺寸。

### 排序与确定性

物品排序：`max(w,h)` 降序 → 面积降序 → `id` 升序。输入顺序不影响结果；相同输入得到逐字节相同的 `PackToJson`。

### 多页与失败

- 页按需惰性创建：只有某物品能放进空页时才新增页，超大物品只进 `unplacedIds`，不产生空页。
- `Pack` 在所有页中全局选最优（Best Short Side Fit，依次比较 `page, y, x`，同分优先不旋转）。
- `error` 取值：`invalid_page_size`（需 1..16384）、`invalid_padding`、`invalid_border`、`invalid_max_pages`、`border_too_large`、`invalid_item`、`duplicate_id`。

## 合成与导出（`src/ui/AtlasImage.wang`）

`AtlasPack` 只算矩形；`AtlasImage` 负责把 RGBA 源位图按打包结果画进整页缓冲，并导出 PNG 字节与 Spine 4.x `.atlas` 文本。纯函数，无文件系统访问。

```wang
import "src/ui/AtlasImage.wang" as atlasImg;

const build = atlasImg.Compose(res, sprites);        // sprites: List<SpriteBitmap>
if (build.ok) {
    const pngBytes = atlasImg.PagePng(build.pages.Get(0));
    const text = atlasImg.SpineAtlasText(res, names); // names: ["page0.png"]
}
```

| 符号 | 说明 |
| --- | --- |
| `SpriteBitmapNew(id, w, h, rgba)` | 源位图，非预乘 RGBA，`rgba.Len() == w*h*4`，行主序顶行在前 |
| `Compose(res, sprites)` | 返回 `AtlasBuild`；按 `rect.page` 生成整页缓冲，背景透明；旋转矩形按顺时针 90° 摆放：`dest(dx,dy) = src(sy, sh-1-dx)` |
| `PagePng(page)` | 输出 RGBA PNG 字节流（`Png.EncodeRgba`，color type 6，存储型 DEFLATE） |
| `SpineAtlasText(res, pageNames)` | 输出 Spine 4.x atlas 文本；多页以空行分隔；区域名 `s<id>` |
| `RegionName(id)` | `"s" + ToString(id)` |

`Compose` 的错误码（`ok=false` 时）：`res.error` 原样返回、`invalid_sprite:<id>`、`duplicate_source:<id>`、`missing_source:<id>`、`size_mismatch:<id>`、`invalid_page:<id>`、`out_of_bounds:<id>`。

`SpineAtlasText` 只输出引擎 `Spine43.AtlasLoad` 能解析的子集：单页、不旋转、`size:`/`filter:`/`pma: false`/`bounds:`。有旋转矩形返回 `rotated_region_unsupported:<id>`，页名非法返回 `unsafe_page_name`，页数不匹配 `page_name_count`，边长超过 8192 返回 `page_exceeds_spine_limit`，空结果返回 `empty`。

## 测试

- `tests/AtlasPack.test.wang`：10 个用例覆盖单页布局、padding/border 间距、旋转开关、多页与 `maxPages`、超大物品不占页、非法参数与重复 id、空输入、输入顺序无关、JSON 确定性、120 件压力无重叠与利用率。
- `tests/AtlasImage.test.wang`：8 个用例覆盖像素写入、顺时针旋转映射、多页合成、各类错误码、确定性、RGBA PNG 头部、`SpineAtlasText` 经 `Spine43.AtlasLoad` 回读、拒绝旋转/非法页名/超限。

解释器与 native 均需通过。
## 离线合图工具（`src/tools/AtlasBuild.wang`，纯 Wang）

读取目录内全部 `*.png`（用 wang 内置 `png_compressed` 解码 RGBA），打包、合成页、写文件：

```powershell
wang run src\tools\AtlasBuild.wang -- --in <pngDir> --out <outDir> `
    [--width 1024] [--height 1024] [--padding 1] [--border 0] [--pages 1] [--name atlas] [--noRotate]
```

输出 `<name>_<i>.png`（未压缩 RGBA PNG 页）、`<name>.atlas`（Spine 4.x，区域名取输入文件主名）、`<name>.json`（`PackToJson`）。stdout 输出一行 JSON：成功 `{"ok":true,"pages":..,"placed":..,"unplaced":..,"pageWidth":..,"pageHeight":..,"out":".."}`，失败 `{"ok":false,"error":".."}` 且退出码 1。错误码：`unknown_option:*`、`missing_option:*`、`missing_value:*`、`invalid_page_size`、`invalid_padding`、`invalid_border`、`invalid_max_pages`、`input_missing`、`no_png_inputs`、`too_many_inputs`、`decode_failed:<file>:<code>`、`unplaced:<name>`、`unsafe_region_name:*`、`duplicate_region_name:*`。

`SpineAtlasTextNamed(res, pageNames, regionNames)` 允许按 item id 指定区域名（缺省 `s<id>`），校验名称合法且不重复。
