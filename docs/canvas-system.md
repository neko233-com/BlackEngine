# CanvasSystem（画布系统）

对标 Unity Canvas 的轻量 UI 骨架，用纯 Wang 实现，目标是几行代码搭出可命中、可裁剪、整屏一批画完的界面。
实现在 `src/ui/canvas_system.wang`，冻结的底层契约仍在 `docs/interface-lock.md` §4.4（`canvas.wang` / `batch.wang` / `event.wang` 只读复用，未改签名）。

命名：本文件公开 API 一律 PascalCase；新编译器无小写别名（`List.New/Get/Len/Push/Set/Clear/Pop`、`string.Len/Substr`）。

## 1. 能力面

| 能力 | 状态 | 说明 |
|---|---|---|
| 多 Canvas | done | 一个 `CanvasSystem` 容纳多层 `CanvasLayer`；每层有 `w/h/scale/SortingOrder/mode/origin` |
| 渲染模式 | done（最小模型） | `ScreenSpaceOverlay` 完整；`WorldSpace` 为 origin 偏移的屏幕矩形，无相机投影 |
| SortingOrder | done | 层按 sorting_order 升序稳定排序；同层按层级前序；z 序 = 合并顺序，越靠后越在上 |
| 层级树 | done | 显式 `parent_id`（-1 = 层根）；DFS 前序：父先于子，兄弟按插入序 |
| RectTransform 解析 | done | 复用 `canvas.rt_solve`；锚点是父矩形比例，偏移是像素；只在根应用 scale，子层不再乘，避免二次缩放 |
| 可见性 | done | `CanvasSetVisible`；父隐藏则整棵子树隐藏（Unity SetActive 语义） |
| 矩形遮罩 | done | `clip=true` 把自身与子树裁到解析矩形；沿层级求交；绘制与命中都走 `draw_rect = rect ∩ clip` |
| 点命中 + z 序 | done | `CanvasHitTest` 从顶向底取第一个可见且落在裁剪矩形内的元素，返回 id，未命中返回 -1 |
| 事件路由 | done（最小） | `CanvasRoutePointer` 只读复用 `event.UiEvent` / `event.dispatch`；按下/抬起/点击/悬停/拖拽由 event.wang 判定 |
| 合批 | done | 所有 solid / glyph quad 走同一个 `BatchBuilder`，atlas id 统一 -1；`CanvasRender` 只 `batch_flush` 一次，目标 = 1 批 |
| 确定性 | done | 固定 z 序，无墙钟、无随机；同输入两跑 `image.frame_hash` 相等 |

## 2. 公开 API

```wang
CanvasNew(w, h, scale, sorting_order, mode) -> CanvasSystem
CanvasAddCanvas(sys, w, h, scale, sorting_order, mode) -> int64   // 返回 canvas id
CanvasSetOrigin(sys, canvas_id, x, y)                             // WorldSpace 最小模型：层根屏幕偏移
CanvasAddElement(sys, canvas_id, parent_id, rt, kind, color, text_value, clip) -> int64  // 返回 element id
CanvasSetVisible(sys, id, visible)
CanvasLayout(sys)                                                // 解析 rect/clip/z 序（脏标记，幂等）
CanvasHitTest(sys, px, py) -> int64                               // 顶可见命中 id，未命中 -1
CanvasRoutePointer(sys, pointer: event.Pointer) -> event.UiEvent
CanvasRender(sys, img: image.Image) -> int64                      // draw calls，目标 1
CanvasStats(sys) -> string
```

`kind` 取 `panel | image | button | text`（solid quad）；`text` 元素把字符喂进同一批的 glyph quad。
`rt` 来自 `canvas.rt_fill()` / `canvas.rt_anchored()`（只读 `canvas.wang`）。

`CanvasStats` 形如：
`canvases=1 elements=1 visible=1 z=1 batches=1 drawn=1`

## 3. 最小示例

```wang
import "../src/ui/canvas_system.wang" as cs;
import "../src/ui/canvas.wang" as canvas;
import "../src/core/image.wang" as image;

@Version("1")

fn build(img: image.Image) -> int64 {
    image.clear(img, 20, 22, 28);
    const sys = cs.CanvasNew(img.w, img.h, 1.0, 0, "ScreenSpaceOverlay");
    // 面板自带裁剪；子图像越界也不会画出面板外。
    const panel = cs.CanvasAddElement(sys, 0, -1, canvas.rt_fill(), "panel", image.pack_rgb(60, 64, 72), "", true);
    const child = cs.CanvasAddElement(sys, 0, panel, canvas.rt_fill(), "image", image.pack_rgb(200, 120, 40), "", false);
    cs.CanvasAddElement(sys, 0, panel, canvas.rt_fill(), "text", image.pack_rgb(235, 235, 235), "OK", false);
    const hits = cs.CanvasHitTest(sys, 5, 5);   // child/text 中较上者
    return cs.CanvasRender(sys, img);         // 1
}
```

事件路由：

```wang
const p = event.pointer_new(x, y, false, true, false);
const e = cs.CanvasRoutePointer(sys, p);  // e.target_id / e.kind = "press"
```

## 4. 坐标与裁剪口径

- y 向下；锚点 (0,0) 左上、(1,1) 右下；solve 得左上原点 + 正 w/h（沿用 `canvas.wang`）。
- 层根矩形 = `(origin_x, origin_y, w*scale, h*scale)`；overlay 的 origin = 0。
- 解析用 `scale=1` 的临时 `canvas.Canvas` 调 `rt_solve`，父矩形已是像素 → 锚点按比例、偏移按像素，不重复缩放。
- `clip_rect` 沿层级求交；`draw_rect = rect ∩ clip_rect`，宽或高为 0 的元素不画也不命中。
- 文本 glyph 是 5×7、步进 6 px；整字落在裁剪矩形外才跳过，边缘半字是最小模型的已知近似。

## 5. 验收证据（本机 Windows x64，新编译器 debug）

测试文件 `tests/canvas_system.test.wang`，11 用例。只跑该文件，未跑全量。

| 命令 | 结果 |
|---|---|
| `wang check tests/canvas_system.test.wang` | ok: 9 module(s), 119 function(s), 19 struct(s) |
| `wang test tests/canvas_system.test.wang` | 11 passed, 0 skipped, 0 failed |
| `wang test tests/canvas_system.test.wang --native` | 11 passed, 0 failed, 0 unsupported |

用例覆盖：锚点偏移+scale 解析、层级子矩形与裁剪求交、SortingOrder 决定命中顶序、可见性与父隐藏子树、指针 press/click/miss 路由、裁剪像素（裁剪外像素保持背景）、solid+text 混合单批（`geom_calls=1 / text_calls=1 / calls=1`）、双跑 `frame_hash` 相等、WorldSpace origin 偏移、`CanvasStats` 精确串。
注：帧 hash 用例解释器耗时约 2.6 s（逐像素 FNV），小缓冲 48×32；耗时非验收项，仅比对相等。

## 6. 未做 / 边界（如实标注）

- **真 3D canvas [未做]**：`WorldSpace` 只是屏幕 origin 偏移，不做相机矩阵、透视/正交投影、z 深度排序或真实 3D 面片提交。需要 [planned] 的相机与 GPU 管线车道。
- **事件系统完整 [未做]**：只路由按下/抬起/点击/悬停/拖拽并回一个 `event.UiEvent`；无事件冒泡/捕获、焦点、键盘/手柄、多指、手势识别、拖放目标解析；`event.wang` 保持只读。
- **跨屏 DPI [未做]**：scale 由调用方传入且每帧固定；无运行期 DPI 变化监听、无按屏独立缩放、无亚像素文本重采样。
- 元素无删除/重排 API（id 即槽位索引，只增不删）；复杂动态界面需要在上层做对象池。
- 遮罩是矩形；圆角/形状/纹理遮罩 [planned]。
- 文本边缘半字按整字跳过裁剪，未做逐像素 glyph 裁剪。
