# UI framework（UI 框架）

命名：本引擎的 UI 系统一律叫 **UI framework / UI 框架**，不叫 UGUI。Unity 的 UGUI 只作能力与性能对照对象。

## 1. 已实现（`done`，实测数字见 `docs/bench.md`）

- Canvas：锚点 / 偏移 / HBox / VBox / 布局组
- 字形：内置 5×7 字体 + mask sprite 缓存（按 字形/字体/尺寸/着色策略 去重，跨控件跨帧复用）+ 整屏合批（几何与字形同一批）
- 事件：命中检测 / 按下 / 释放 / 点击 / 悬停，脏标记驱动重绘
- 控件：标题、按钮、进度条、列表、详情面板
- 性能：200 控件 640×360 **5 ms**、320×180 **3 ms**，**整屏总批次 = 1**

## 2. 虚拟列表（native 虚拟化，本轮新增）

照 Unity 项目里那套 virtual list 组件的用法对齐：**数据有多少条都行，只实例化可见行**。

### 2.1 能力面

| 能力 | 说明 |
|---|---|
| 行复用池 | 固定行高与可变行高两种；回收后重填内容，不重新分配控件 |
| 可见区裁剪 | 只对 `[first_visible, last_visible]` 范围做布局与绘制 |
| 百万级条目 | 只保存数据访问器（数据源按索引取），不建全量控件对象 |
| 跳转 | `scroll_to_index(i, align)`：`top` / `center` / `bottom` |
| 平滑滚动 | 惯性 + 吸附，`set_velocity(v)` |
| 变高行 | 依赖高度缓存（已测高度复用，未测过的高度按预估并回填） |
| 空/短列表 | 条目不足一屏时不出现空白区，滚动条按内容长度隐身 |

### 2.2 硬约束

- **内存随可见行数增长，不随条目总数增长**：10 万条 vs 100 万条，驻留控件数必须相同（给实测）
- 滚动一帧只重填发生变化的行，未变化的行不触发重布局（脏标记按行）
- 不引入新的 draw call：虚拟列表与其余 UI 仍合批，整屏批次目标仍 = 1
- 只依赖现有 `src/ui/*`，无宿主 FFI、无 GPU

### 2.3 验收（native AOT debug，Windows x64）

探针 `tests/VirtualListProbe.wang`（`wang build-bin --backend native --no-plugins` 后跑产物）；解释器冒烟用例在 `tests/VirtualList.test.wang`。

| # | 项 | 实测 | 结论 |
|---|---|---|---|
| 1 | 10 万 vs 100 万驻留控件 / 内存 | 10 万：bound=20、pool=20、留存 1420 B（0.00 MB）；100 万：bound=20、pool=20、留存 1420 B（0.00 MB）；留存差 **0.00%**（≤5%） | PASS |
| 2 | 滚动帧耗时 640×360 | 10 万：P50 **1.60 ms** / P99 **2.39 ms**；100 万：P50 **1.80 ms** / P99 **2.60 ms**（kloop=5，10 样本）；静态 200 控件 640×360 draw 基线 4 ms（`docs/bench.md` §1.2） | PASS |
| 3 | `scroll_to_index` 落点误差 | top / center / bottom 三对齐均 **0.00 px** | PASS |
| 4 | 变高 1 万条首行单调 | 100 帧滚动首行索引不回退，末值 77，monotonic=yes | PASS |
| 5 | 整屏 draw call | 虚拟列表 + 其余控件仍 **1** 批 | PASS |
| 6 | 双跑同输入帧 hash | 两次独立构建同输入 `frame_hash` 相等（`double_run_same_input_hashes_equal`） | PASS |

未测 / 边界（如实标注）：

- **宿主进程 RSS 未测**：stdlib 无 RSS 探针，上表内存口径是引擎侧记账留存字节（`vl_retained_bytes` = 池内行 64 B/个 + 标签字符 + 高度缓存 8 B/条）；宿主堆峰值差未采。
- **解释器 640×360 帧耗时未测**：逐像素光栅在解释器上过慢（口径见 `docs/bench.md` §6），表内耗时为 native AOT；解释器套件只跑小缓冲冒烟。
- 变高行未测过的高度按 `estimate_h` 预估，行绑定后回填缓存；已测高度跨帧复用。
- 惯性/吸附：`vl_step` 内速度 ×0.90 衰减、低于 1 px/帧停住，边界自动吸附；fling 松手后的长距离滑行曲线未单独压测。

## 3. Text / Text3D（D3）

### 3.1 能力面

| 能力 | 说明 |
|---|---|
| 字形表 | 内置 5×7 点阵，ASCII 32–126 共 95 字，纯 Wang 常量表，不引外部字体文件 |
| 换行 | 显式 `\n` 强制断行；按最大宽度贪心折行，单行不超宽 |
| 对齐 | 左 / 中 / 右，按行宽在盒宽内取原点 x |
| 字距 / 行距 | `tracking` 每字附加间距；`line_gap` 行间距，行高 = 7·size + gap |
| 颜色 / 透明度 | 沿用 `Batch.wang` 顶点 tint，不按颜色切批 |
| 合批 | 文本 quad 走现有 batch 提交，同材质文本与其余 UI 元素共 1 次 draw call |
| Text3D | 世界空间文本；billboard（面片面向相机）/ 固定朝向两模式；位置 + 缩放 + 朝向；按距离做屏幕空间尺寸校正（下限 0.25×） |

### 3.2 边界（如实标注）

- 字形是等宽 5×7 点阵，无抗锯齿、无 SDF 矢量缩放；放大后可见像素锯齿。SDF 字形 `planned`。
- Text3D 当前只产出朝向基向量与校正后缩放，面片的 GPU 实例化提交 `planned`，等真 GPU 管线车道。
- 无外部字体文件加载；字形表不可运行时替换。

### 3.3 验收（解释器套件，Windows x64）

探针 `tests/Text.test.wang`（7 用例）：

| # | 项 | 实测 | 结论 |
|---|---|---|---|
| 1 | ASCII 32–126 字形覆盖 | 95 字均有 7 行字形；空格全空，其余非空 | PASS |
| 2 | 折行 | 超宽文本折成 ≥2 行，每行 `line_width ≤ max_width` | PASS |
| 3 | 对齐 | 左 0 / 中 `(W-L)/2` / 右 `W-L` | PASS |
| 4 | 合批 | 100 个文本图元提交后 `batch_flush` 返回 **1** 次 draw call | PASS |
| 5 | Text3D billboard | 前向 = normalize(pos − cam)，与相机方向一致 | PASS |
| 6 | Text3D fixed | 保留作者给定朝向轴 | PASS |
