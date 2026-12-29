# gpu_ui —— GPU 绘制 UI batch quad，软件基线对照

## 闭环

`src/graphics/gpu_ui.wang::ui_probe(w,h)`：
1. 用 `src/ui/batch.wang` 的 `batch_new / batch_begin / batch_quad` 生成 3 个矩形 quad；
2. `batch_flush(b, sw)` 得软件 UI 基线（1 个合并 draw call）；
3. 从 `b.verts` 取每 quad 4 顶点，展开为 6 顶点 GPU vertex buffer；
   颜色编码进 uv（palette 纹理 texel），位置从像素坐标转 NDC；
4. GPU 画一批矩形，回读与软件基线逐像素比较。

## 实测数字（64×48）

```
gpu_ui: 64x48 quads=3 calls=1 gpu_px=1176 sw_px=1176 match=3072 mismatch=0
```

3072/3072 像素完全一致（整数对齐 quad、无 AA、blend 关闭）。

## 本机 native AOT 注意事项（不是引擎代码改动）

`batch.batch_quad(b, 4, 4, 24, 16, ...)` 直接传 float64 字面量跨模块调用时，native AOT
会把坐标变成极小值，导致 batch_flush 与 GPU 都画出全黑（interpreter 正常）。
修复方式在**本模块内**：先把坐标绑到 `const x: float64 = 4.0;` 等局部变量再传入。
用 native probe 佐证：
```
literal args  -> v.x int=0, px55=0
local f64 args -> v.x int=4, px55=14430256
```
没有修改只读的 `src/ui/batch.wang`。若后续修复 AOT 的跨模块 f64 字面量传递，可移除该 workaround。

## 测试

```
wang check src/graphics/gpu_ui.wang        # ok
wang check tests/gpu_ui.test.wang           # ok
wang test tests/gpu_ui.test.wang -j 1        # 3 passed
wang test tests/gpu_ui.test.wang -j 1 --native # native: 3 passed
```

无 loader 时返回 `ok=false` + `vk.vulkan_loader_missing()`；测试用 `if !vk.linked() { return; }` 保护。