# UI lane notes — built-in 5x7 font, atlas, dirty-flag batching, events, canvas, widgets

本车道交付 BlackEngine 官方 **UI framework（UI 框架）**，纯 Wang，无宿主 FFI。命名规则：本项目 UI 系统一律称 UI framework / UI 框架，不称 UGUI（UGUI 仅作 Unity 侧对照）。签名以
`docs/interface-lock.md` §4.4 为准；下列条目与冻结签名一一对应。

## 交付文件

- `src/ui/text.wang` — 内置 5×7 点阵字体，覆盖 ASCII 32..126；`glyph_rows` / `text_width` / `draw_text`，支持像素缩放与颜色；另提供烘焙字形图集 `glyph_atlas_new` / `atlas_glyph_row` / `glyph_index_of` / `glyph_row`（95 字形 ×7 行掩码，扁平 int64 表，供合批采样复用）。
- `src/ui/atlas.wang` — 行式装箱图集：`atlas_new` / `atlas_add` / `atlas_find`，记录 uv / 像素矩形。
- `src/ui/batch.wang` — 脏标记驱动的批构建器：`batch_begin` / `batch_quad` / `batch_glyph_quad` / `batch_flush` / `batch_stats`；合批键只按 atlas（+clip 矩形，规划中），颜色走顶点色；`dirty=false` 跳过重建；批次统计 `geom_calls` / `text_calls` / `batches.Len()`。
- `src/ui/event.wang` — 射线命中 + 指针事件分发（hover / press / release / click / drag），层级优先级（顶层优先）。
- `src/ui/canvas.wang` — RectTransform 锚点求解（stretch / anchored / pivot / offset）、Canvas 缩放、水平/垂直布局组（padding + spacing）。
- `src/ui/widgets.wang` — Image / Panel / Text / Button 控件；`widgets_draw` 把几何 quad 与标签字形 quad 喂进同一批构建器，单次 flush；按钮带 hover / press 视觉态。
- `src/demo_ui.wang` — 可独立运行的仿 Unity Inspector 场景：面板、标题、Play/Save 按钮、进度条、列表项；200 控件同屏；跑合批 / 脏标记 / 整屏耗时基准并落 PNG。
- `tests/ui_batch.test.wang` — 9 用例：同图集异色并一批、异图集拆批、dirty 二次 flush 不重建、图集往返、行换行、几何+字形共一批、字形落墨、烘焙图集与源字模一致。
- `tests/ui_canvas.test.wang` — 4 用例：fill 铺满父级、anchored 锚点偏移、hbox / vbox 布局。
- `tests/ui_event.test.wang` — 5 用例：命中 / 未命中、press、click、hover、顶层优先。
- `tests/ui_text.test.wang` — 3 用例：字模非空（A ≥5 非空行、0/g 非空、空格全空）。

## 验证记录（本机实跑）

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\ui\text.wang
# ok: 4 module(s), 80 function(s), 3 struct(s)
& $w check src\ui\atlas.wang
# ok: 1 module(s), 4 function(s), 2 struct(s)
& $w check src\ui\batch.wang
# ok: 4 module(s), 83 function(s), 7 struct(s)
& $w check src\ui\event.wang
# ok: 2 module(s), 33 function(s), 8 struct(s)
& $w check src\ui\canvas.wang
# ok: 2 module(s), 35 function(s), 8 struct(s)
& $w check src\ui\widgets.wang
# ok: 8 module(s), 129 function(s), 16 struct(s)
& $w check src\demo_ui.wang
# ok: 10 module(s), 150 function(s), 16 struct(s)
& $w test . -j 4
```

`wang test . -j 4` 套件原始汇总行：

```
result: 82 passed, 0 skipped, 0 failed, 82 total
```

本车道 21 个用例（ui_batch 9 + ui_canvas 4 + ui_event 5 + ui_text 3）全部 `ok`。

## 性能证据（native AOT，debug 构建，本机实测）

基准程序：`src/demo_ui.wang`，构建命令
`wang build-bin src/demo_ui.wang --backend native --no-plugins -o build\demo-ui`。

### 1) 合批 draw call（N = 50 / 200 / 500，native AOT）

朴素基线口径：每个控件 1 次填充调用，每个带文字控件再加 1 次文字绘制，全程不做合并。
合批键 = `atlas_id`；控件颜色写入 `UiVertex.color`（顶点色），**不按颜色连续段切批**。
文字已走**字形图集 + 合批**：95 个 ASCII 字形预烘进固定格子的 `GlyphAtlas`，每个字符变成带图集 UV + 顶点色的 glyph quad，与普通图元走同一条合批路径。

| N | 控件数 | geom 批 | text 批 | 总 draw call | 带文字控件数 | 二次 flush（dirty=false） | 重建 ms | 脏标记跳过 ms | 朴素 call | 合批倍数（朴素 / 总） |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 50  | 117  | 1 | 1 | **1** | 62  | 1 | 1 | 0 | 179  | 179.0 |
| 200 | 417  | 1 | 1 | **1** | 212 | 1 | 3 | 0 | 629  | 629.0 |
| 500 | 1017 | 1 | 1 | **1** | 512 | 1 | 6 | 0 | 1529 | 1529.0 |

原始 stdout（native）：

```
batch N=50: controls=117 geom_calls=1 text_calls=1 total_calls=1 text_widgets=62 cached_calls=1 rebuild_ms=1 dirty_ms=0 naive_calls=179 merge_ratio=179.0
batch N=200: controls=417 geom_calls=1 text_calls=1 total_calls=1 text_widgets=212 cached_calls=1 rebuild_ms=3 dirty_ms=0 naive_calls=629 merge_ratio=629.0
batch N=500: controls=1017 geom_calls=1 text_calls=1 total_calls=1 text_widgets=512 cached_calls=1 rebuild_ms=6 dirty_ms=0 naive_calls=1529 merge_ratio=1529.0
```

- **整屏单批**：本场景全部控件与字形共用 `atlas_id=-1`、无 clip 差异，几何 quad 与 glyph quad 落在同一个 `DrawBatch`，整屏 = **1 个 batch**。`geom_calls` / `text_calls` 是该批次内是否含几何 / 字形的标记，不是独立批次。
- **诚实口径**：当前实际批次数 = 1。若未来出现第二张图集（独立精灵纹理）或不同 clip 矩形，合批键会按 atlas_id / clip 拆成多批；拆批原因 = 图集不同或裁剪矩形不同。当前不存在第二张图集，故未拆批。
- **脏标记确实跳过重建**：首次 flush 后 `dirty=false`，第二次 flush 直接复用缓存批次，`dirty_ms=0`，`cached_calls == total_calls`。
- 基准程序 `benchmarks/bench.wang`（基准车道拥有，本车道未改）的 `text_raster` 列仍按带文字控件数统计；其 `total_calls` 来自 `widgets_draw` 返回值，改造后 = 1。

### 2) 整屏 UI 绘制耗时（200 控件，native AOT）

改造前（文字逐控件栅格）与改造后（字形图集合批）对照，同一台机器：

| 分辨率 | 改造前 total ms | 改造后 total ms | 解释器对照 total ms |
|---|---:|---:|---:|
| 320×180 | 5  | **3**  | 2160 |
| 640×360 | 13 | **5**  | 5680 |

原始 stdout（改造后 native）：

```
screen 320x180: total_ms=3 controls=200 geom=1 text=1 total=1
screen 640x360: total_ms=5 controls=200 geom=1 text=1 total=1
```

优化手段（均在本车道自有文件内，未改 `src/core/*`）：

- **不透明快路径（`batch.wang`）**：矩形裁剪一次，行内连续 span 直写 `img.rgb`，一次下标计算、无 alpha 混合、无逐像素边界检查；透明 / 图集 blit 路径仍为规划项。
- **字形图集复用（`text.wang` / `batch.wang`）**：95 字形预烘成扁平行掩码表，同一字形复用同一份点阵，不重复生成；glyph quad 只采样烘焙格，透明像素保留帧缓冲。

### 3) 与朴素做法的差值

以 N=500 为例：朴素 1529 次 draw call，合批后总 **1 次**（几何与字形共用一个批次），减少 1528 次（约 1529×）。

### 4) 帧一致性与文字落墨证据

改造前后同一 UI 画面 `frame_hash` 逐位相等（未因批次顺序变化而漂移）；标题栏文字区域非背景像素数 `title_ink_px=250`，与改造前一致：

```
still: widgets=417 draw_calls=1 title_ink_px=250 frame_hash=8600383020589102 saved=build/shots/ui.png
frame_hash=8600383020589102   # native
frame_hash=8600383020589102   # 解释器
frame_hash=8600383020589102   # 改造前基线
```

逐像素一致性判定：`image.frame_hash` 对整屏 RGB 汇总；三方（native / 解释器 / 改造前基线）哈希相等，即整屏像素全等。标题栏矩形 `[12,4]-[272,22]` 内非背景像素 250，与改造前相同。

## 能力清单与状态标签

### text.wang
- `[implemented]` 字符→索引查表（LUT 覆盖 ASCII 32..126，引号 / 反斜杠 / 花括号已转义）。
- `[implemented]` `glyph_rows(ch)`：7 行、每行 5-bit 行掩码；未知字符返回全零。
- `[implemented]` `text_width(size, s)`：等宽 advance = 6·size。
- `[implemented]` `draw_text(img, x, y, size, color, s)`：按 size 放大画像素块，裁剪在函数内完成。
- `[implemented]` 烘焙字形图集：`glyph_atlas_new` 预烘 95 字形 ×7 行扁平掩码表，`atlas_glyph_row` 采样；`glyph_index_of` / `glyph_row` 供合批路径复用，不重复生成点阵。

### atlas.wang
- `[implemented]` 行式装箱：`cursor_x / cursor_y / row_h`，超宽换行到下一行。
- `[implemented]` `atlas_add` 记录矩形；`atlas_find` 未命中返回 `id=-1` 零矩形。
- `[planned]` 天空线（skyline）装箱与图集纹理运行时采样；当前仅存矩形元数据。

### batch.wang
- `[implemented]` `batch_new` / `batch_begin`（标 dirty 并清空）/ `batch_quad` / `batch_glyph_quad`。
- `[implemented]` 合批：同 `atlas_id` 连续段合并为一个 `DrawBatch`；颜色存顶点 `UiVertex.color`，不按颜色切批；`batch_flush` 返回发出的 draw call 数。
- `[implemented]` 不透明矩形快路径：裁剪后行 span 直写 RGB。
- `[implemented]` 字形 blit：glyph quad 采样烘焙图集格，墨像素取顶点色，透明像素保留帧缓冲。
- `[implemented]` 统一批次统计：`geom_calls` / `text_calls`（批次内是否含几何 / 字形），`total = batches.Len()`。
- `[implemented]` 脏标记：`dirty=false` 时 flush 直接返回缓存批次，不重建。
- `[implemented]` `batch_stats` 输出批数 / 顶点数 / 重建次数。
- `[planned]` clip 矩形作为第二合批键；独立精灵图集纹理 uv 采样填充；透明混合快路径。

### event.wang
- `[implemented]` `hit_rect(px, py, x, y, w, h)`：int64 指针坐标转 float64 后矩形包含判断。
- `[implemented]` `dispatch(pointer, ids, rects)`：从列表尾部（最上层）向前找首个命中；kind 映射 pressed→press、released→click、down→drag、否则 hover；未命中 `target_id=-1, kind="none"`。
- `[implemented]` 层级优先级：顶层控件先命中、先响应。
- `[planned]` 拖拽位移跟踪（drag delta）、事件冒泡与遮挡穿透规则。

### canvas.wang
- `[implemented]` `rt_fill()`：stretch 锚点铺满父级。
- `[implemented]` `rt_anchored(min, max, off_min, off_max)`：锚点 + 偏移 RectTransform。
- `[implemented]` `rt_solve(canvas, parent, rt)`：求解最终矩形（y 向下，anchor 0,0 左上、1,1 右下）。
- `[implemented]` 布局组：`layout_hbox` / `layout_vbox`，支持 padding 与 spacing（冻结签名之外的新增符号）。
- `[planned]` 锚点中心 pivot 偏移的完整几何、自适应换行、对齐枚举（左 / 中 / 右）。

### widgets.wang
- `[implemented]` `widget_new` / `widget_image` / `widget_button` / `widget_text`；`panel` 用 kind 字符串构造。
- `[implemented]` `widgets_draw`：几何 quad 先入队、标签字形 quad 随后入队，同一 `BatchBuilder` 单次 flush；提交顺序保证几何在下、字形在上，不被回填覆盖；返回总批次数（geom / text 细分在 builder 上）。
- `[implemented]` 按钮视觉态：hover 提亮 +22、press 压暗 -32，逐通道 clamp 0..255。
- `[implemented]` 标签在控件矩形内水平 / 垂直居中。
- `[implemented]` 文字图集合批：每字符一个 glyph quad，采样烘焙图集，与几何共用一批。
- `[planned]` ProgressBar 专用控件（demo 内用两个 image 矩形叠加表达）、可滚动列表。

## PNG 落盘（已修复）

- **[implemented]** native AOT 可正常落盘 `build/shots/ui.png`，退出码 0。
- 修复归属：挂起根因是 Cranelift AOT 不保持模块级全局 List 状态，`png.wang` 的 `XOR_TABLE` 每次调用被重建；该表已由 png 层改为无全局状态（表在 `encode` 内建好后串参数下传）。**这是 png 底座层的修复，不是 UI 层的功劳**；UI 车道仅按底座既有接口调用 `image.save_png`。
- 产物：`build/shots/ui.png`，691,678 字节 = **0.66 MB**，PNG 签名 `137,80,78,71,13,10,26,10`；native 与解释器 `frame_hash` 一致。

## 其他车道边界

- `src/core/*`、`src/render/*`、`src/main.wang` 由对应车道拥有；本车道只按 §4.4 签名消费 `image` / `bmath` / `png` 底座。
- 本车道未改任何 `.rs` / `Cargo.toml` / `Cargo.lock` / 构建脚本，未执行 git commit / push，未新增 CI。
