# Inspector 音频选段

[audio_range.wang](../src/audio_range.wang) 仅保存选段、播放起点和可见范围。坐标以源音频的采样帧为单位，立体声的一对左右样本计为一帧。支持 1 至 16777216 帧、8000 至 384000 Hz。模块不持有 PCM，不调用 GUI、设备或墙钟。创建一次 `View` 后，交互和坐标换算只读写已有对象上的整数与布尔值。

## 状态与手势

在 `editor/src/` 中使用 `import "audio_range.wang" as ar;`。每条音轨保存独立的 `ar.view(frames,rate)`。更换素材时调用 `ar.reset(v,frames,rate)`。无效参数会清除旧素材状态并将 `v.ok` 置为假。

- 视窗为 `[v.first,v.last)`，选段为 `[v.start,v.end)`，均含起点、不含终点。反向拖选也按帧序排列。`v.head` 是静止时的播放起点。点击只移动起点并清除选段。
- 鼠标按下时调用 `ar.begin(v,x,left,width)`。宿主负责纵向命中测试和捕获鼠标。移动调用 `ar.drag`，松开调用 `ar.release`，三者使用相同参数。拖出左右边缘会钳位到视窗边界。失焦或取消时调用 `ar.cancel(v)`，恢复之前的选段、拖动方向和循环状态。
- 滚轮调用 `ar.zoom(v,x,left,width,inward)`。放大将可见帧数减半并向上取整，缩小将可见帧数翻倍。以鼠标所在帧为锚，触及素材首尾时优先保证视窗不越界。`ar.pan(v,deltaFrames)` 用帧数平移，正值向后。`ar.fit(v)` 显示全段，`ar.zoom_selection(v)` 只显示选段。
- 键盘微调用 `ar.nudge(v,deltaFrames,extend)`。常规方向键从播放起点移动并清除选段。按住 Shift 时传入 `true`，固定锚点并移动活动端，可以越过锚点反向选择。超出可见范围时自动平移到活动端。`ar.select(v,start,end)` 可直接设置精确区间。`ar.clear(v)` 取消选段并保留起点。
- 拖选期间视窗和键盘操作暂不生效。缩放、平移等操作在到达边界、无需变化时返回 `false`。仅当视窗或绘制尺寸改变时需要重新查询峰值。

## 连接波形和播放

横坐标与 `left` 使用同一坐标系，`width` 为绘制列数。`ar.at` 将每列映射到首个源帧，最右侧边界 `left+width` 对应 `v.last`。放大后相邻列可能共享同一帧。查询[波形峰值](../src/audio_peaks.wang) 时，每列至少覆盖一帧。

```wang
let a=ar.at(v,x,left,width);
let b=Math.Imax(a+1,ar.at(v,x+1,left,width));
if(b<=index.processed && peaks.query(index,a,b,channel)){
    // Read index.low and index.high for this column.
}
```

以上片段用于 `left <= x < left+width`。高亮范围使用 `ar.selection_left(v,left,width)` 到 `ar.selection_right(v,left,width)`，不含右端。压缩视图中单帧选段也能占一列。仅当右端大于左端时绘制。游标先判断 `v.first <= frame < v.last`，再调用 `ar.pixel(v,frame,left,width)`，避免将不可见游标贴到边缘。

[播放器](../src/audio_player.wang) 使用 `ar.play_from(v)` 和 `ar.play_until(v)`。有选段时只播选段，否则从播放起点播到文件末尾。`ar.toggle_loop(v)` 仅在有选段时切换循环，`ar.looping(v)` 返回当前是否循环。清空选段同时关闭循环。宿主负责取得播放授权和控制设备。

离线预览可调用 `ar.playhead(v,elapsedFrames)`，传入自本次播放开始以来经过的源音频帧数。循环时按区间长度取余，非循环播放结束后返回 -1。`ar.millis(v,frames)` 仅用于显示，按采样率向下取整，不将毫秒值写回选段。

## 验证

在仓库根目录用 pwsh 7.7+ 执行

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','editor/tests/audio_range.test.wang','-j','1') 120
Invoke-BeProcess $wang @('test','editor/tests/audio_range.test.wang','-j','1','--native') 300
```

本机解释器和原生测试均为 6/6 通过。覆盖单帧素材、最大帧长、边界映射、反向拖选、取消回滚、锚定缩放、键盘跨越锚点和循环取余。测试不打开音频设备。
