# 有向拖尾丝带（TrailRibbon）

`src/game/Trail.wang` 负责采样环形缓冲与寿命/宽度/颜色演化；`TrailRibbon.wang` 把采样中心线挤出为**有向**三角丝带，支持斜向段、斜接（miter）限位、按寿命渐细渐隐、弧长 UV、图像裁剪与非黑 PNG 落盘。保留旧 `TrailDrawInto` 轴对齐盖章路径不变，新增模块为独立可选库（`main.wang` 不导入）。

## API

```wang
import "../src/game/Trail.wang" as trail;
import "../src/game/TrailRibbon.wang" as ribbon;
```

- 类：`TrailRibbonVertex { x, y, u, v, width, color, alpha }`、`TrailRibbon`（固定容量：`capacity/count/segments/triangles/total_length/max_miter/verts/valid`）。
- 构造：`TrailRibbonNew(capacity)` 预分配全部顶点与段标志；`TrailRibbonNewFor(t: Trail)` 按拖尾容量创建。`TrailRibbonBuild(t, r)` 原地重写既有槽位，不增长。
- 查询：`TrailRibbonCapacity/Count/SegmentCount/Triangles/TotalLength/VertexAt/SegmentValid`；`TrailRibbonSetMaxMiter(r, m)` 设置斜接倍率上限（≥1，默认 2）。
- 绘制：`TrailRibbonDraw(r, img)` 用当前几何直接光栅化；`TrailRibbonDrawImage(t, r, img)` 构建后绘制。返回绘制像素/顶点统计（见实现）。

## 语义

- 每个中心线采样产生左右一对顶点，切线法向偏移半宽；相邻段方向不同时使用斜接点，超过 `max_miter` 截断。
- 颜色与 alpha 按点寿命衰减；宽度随寿命渐细；`u` 为累计弧长归一化，`v` 左 0 右 1。
- 退化输入（点数 < 2、零长度相邻点、`life=0`、过期点）产生 0 段而不崩溃；图像边缘外像素裁剪。
- 无时钟、无随机、无全局状态：相同 Trail 状态产出逐位一致的几何与像素。

## 已知边界

- 仅软件图像绘制（`image.Image`）；未接 GPU 三角批次/材质/渐变色带纹理，未接入编辑器预览。
- 仅 2D 屏幕空间；无 3D 世界空间相机投影或深度遮挡。

## 验收

```powershell
../wang/target/debug/wang test tests/TrailRibbon.test.wang -j 1
../wang/target/debug/wang test tests/TrailRibbon.test.wang -j 1 --native
../wang/target/debug/wang test tests/Trail.test.wang -j 1
```

- `tests/TrailRibbon.test.wang` 9 项：有向挤出非轴对齐、宽度/颜色随寿命渐细、锐角斜接限位、重复构建逐位一致、图像边缘裁剪、固定容量复用不增长、退化输入、过期点清空、PNG 落盘非黑且确定。
- 落盘：`build/shots/trail-ribbon.png` 96×64 RGB，18,564 字节，SHA-256 `b973798724975ea17add04175896754f274b141e8b54476568aad098d4225d2a`，非黑像素 1016，`frame_hash_mod=368980169`。
