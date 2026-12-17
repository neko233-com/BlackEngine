# 硬件画布与逐像素检查

## 从 Agent 取一帧

在仓库根目录用 Windows x64、pwsh 7.7+ 和支持 OpenGL 4.3 的显卡。两次运行都需要新的输出文件名。输出父目录必须存在。默认路径只验证给定画布，加上 verify 会先跑混排、容量和恢复检查。

```powershell
$tag = [guid]::NewGuid().ToString('N')
$source = 'examples/preview/Station.canvas'
pwsh -NoProfile -File ./tools/be.ps1 cui canvas-gpu $source "build/$tag.png"
pwsh -NoProfile -File ./tools/be.ps1 cui canvas-gpu $source "build/$tag-check.png" verify
pwsh -NoProfile -File ./tools/test-canvas-gpu.ps1
```

最后一条命令在临时目录测试正常绘制、空画布、重复输出、超限和错误文件。前两条命令每次输出一行 `blackengine.canvas-gl-check/1` JSON。先检查进程退出码和 ok，成功时读取 png 和 asset。asset 包含分辨率、renderer、quads、draw_calls、uploads、readbacks、closed、frame_hash、cpu_hash 和 mismatch_pixels。哈希按有符号 64 位整数读取。比较的是圆角和空间投影前的 RGB。失败返回非零和 stage、error，像素不符时还会给出首个差异的坐标和颜色。编译与读回都在受管目录内执行，检查 PNG 头尾和尺寸后才拷贝到新路径。拒绝网络路径、链接和备用数据流。

本机 RTX 2080 SUPER 验证结果如下。每行画面 320×180，57,600 个像素都与 CPU 一致。

| 内容 | 四边形 | 硬件绘制调用 | 像素差异 |
| --- | ---: | ---: | ---: |
| Station，3 个按钮 | 98 | 1 | 0 |
| 50 个按钮，32 个普通和加色粒子 | 595 | 3 | 0 |
| 移动这 32 个粒子 | 595 | 3 | 0 |
| 粒子全部失效 | 563 | 1 | 0 |

该组还验证了 95 个 ASCII 字形、640 个四边形满载、拒绝第 641 个、非法字形、清空恢复和重复关闭。数字只覆盖该设备与测试素材。不同驱动的混合舍入可能产生差异，核验命令会报告失败。绘制次数只计算画布纹理的 glDrawArrays，不含编辑器窗口合成、读回或三维投影。

## 在运行时提交

1. 用 [canvas_gl.open](../src/graphics/canvas_gl.wang) 创建固定宽、高和四边形容量的设备。每边 1 到 4096，像素总数最多 9,437,184，容量 1 到 262,144。检查 ready 和 error。设备在创建线程使用并关闭，持有自己的隐藏 WGL 上下文、RGBA8 目标和暂存内存。调用结束恢复原上下文。
2. 调用 CanvasPrepare(sys)，然后 submit(d,sys.batch,background)。背景为 24 位 RGB。每个四边形占 32 字节，非空提交只更新一次存储缓冲。连续的同图集、同混合方式内容共享绘制，不跨越其它批次排序。字形采用 5×7 掩码。图形范围限纯色矩形、位图字形和纯色粒子，未加入任意材质采样。
3. 需要 CPU 图像时调用 readback(d,img)，尺寸须一致，只写 RGB。提交失败后不可读回旧帧。需要现有空间画布的拾取和投影时用 refresh(d,surface) 完成准备、提交、读回和发布，成功后调用 world_canvas.draw_published。动态效果由调用方决定何时刷新。普通 world_canvas.draw 仍会自动重绘动态内容。
4. 用 close(d) 释放设备。编辑器 F8 和 [PM 回放](canvas-testing.md) 仅在显式请求时打开硬件。编辑器会读回并编码成窗口绘制命令，成本包含同步和传输。请用实际项目另测吞吐。

## Vulkan 不透明矩形探针

`src/graphics/gpu_ui.wang::ui_probe(w,h)`：
1. 用 `src/ui/batch.wang` 的 `batch_new / batch_begin / batch_quad` 生成 3 个矩形 quad；
2. `batch_flush(b, sw)` 得软件 UI 基线（1 个合并 draw call）；
3. 从 `b.verts` 取每 quad 4 顶点，展开为 6 顶点 GPU vertex buffer；
   颜色编码进 uv（palette 纹理 texel），位置从像素坐标转 NDC；
4. GPU 画一批矩形，回读与软件基线逐像素比较。

### 实测数字（64×48）

```
gpu_ui: 64x48 quads=3 calls=1 gpu_px=1176 sw_px=1176 match=3072 mismatch=0
```

3072/3072 像素完全一致（整数对齐 quad、无 AA、blend 关闭）。

### 本机 native AOT 注意事项

`batch.batch_quad(b, 4, 4, 24, 16, ...)` 直接传 float64 字面量跨模块调用时，native AOT
会把坐标变成极小值，导致 batch_flush 与 GPU 都画出全黑（interpreter 正常）。
修复方式在**本模块内**：先把坐标绑到 `let x: float64 = 4.0;` 等局部变量再传入。
用 native probe 佐证：
```
literal args  -> v.x int=0, px55=0
local f64 args -> v.x int=4, px55=14430256
```
验证跨模块 f64 字面量传递后再评估是否移除局部变量。

### 测试

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
foreach ($name in 'gpu_ui','canvas_gl','ui_batch_prepare') {
    Invoke-BeProcess $wang @('test',"tests/$name.test.wang",'-j','1') 120
    Invoke-BeProcess $wang @('test',"tests/$name.test.wang",'-j','1','--native') 300
}
```

缺少硬件时条件测试会提前返回。需要硬件证据时请使用上面的 verify 命令。

无 loader 时返回 `ok=false` + `vk.vulkan_loader_missing()`；测试用 `if !vk.linked() { return; }` 保护。

## 用保存的发射器验收

```powershell
$tag = [guid]::NewGuid().ToString('N')
pwsh -NoProfile -File ./tools/be.ps1 cui canvas-gpu examples/preview/Signal.canvas "build/$tag.png" tick=17 verify
pwsh -NoProfile -File ./tools/test-canvas-bindings.ps1 -TraceDir "build/signal-$tag"
```

[Signal](../examples/preview/Signal.canvas) 在 384×216 纹理中交错排列控件与五个发射器。第 17 帧提交 127 颗粒子、446 个四边形，实测 5 次绘制。GeForce RTX 2080 SUPER 上 82944 个像素的 RGB 与软件参考一致。脚本再检查回到起点后的纹理、按钮 UID 和空间投影。具体设备与摘要见输出目录的 report.json。
