# UI framework（UI 框架）

新文字控件使用 Label。选中后可直接调整描边和投影、切换 SDF、编辑字距行距或选择项目预设。参见[项目字体库、多语言按需加载和 3D 字形](dynamic-font.md)。文中的 5×7 字形表说明仅适用于早期 text 控件。

需要从 PSD、画布或预制体开始时，先看[编辑器与 Agent 工作流](canvas-assets.md)。同一份 UI 文档可用于屏幕覆盖层和带深度的世界画布。

| 使用情景 | 内置模块与调用顺序 |
|---|---|
| 角色卡、对话和商店 | `UiDocument.Open` 读取画布，`UiProfile.Configure` 绑定文案和操作，`Write` 更新字段，`Draw` 或 `Project` 绘制。 |
| 响应式菜单 | `LayoutGroup.New` 选择 horizontal、vertical 或 grid，调用 Add、Padding、Gaps、SafeArea 后 Apply。 |
| 背包与图鉴 | `CollectionView.New` 配置列数和行高，Refresh 提交有稳定键的数据源。滚动或布局变化后 Sync，多个列表共用一次路由时分别调用 Handle。 |
| 页面与弹窗 | `Navigation.New` 注册页面根节点和初始焦点，用 Open、Back 切换。模态层应位于被遮挡页面上方。键盘、手柄和指针走同一个栈。 |
| 2D 动画与拾取 | `Sprite2D.Png` 创建图集，Add 记录区域和轴心，Clip 指定帧和刻度，Actor 按 Play、Seek、Sync 更新。Pick 依据透明度和裁剪拾取。 |
| 字体和可读性 | `Typography.New` 的 Register 和 Define 共享字库和样式，Scale 统一调整字号，fit 在空间不足时缩小，ellipsis 仅在文本超出宽高时以省略号截断（可容纳的多行文本保持完整，不计入 overflow）。 |

命名：本引擎的 UI 系统一律叫 **UI framework / UI 框架**，不叫 UGUI。Unity 的 UGUI 只作能力与性能对照对象。

## 1. 已实现（`done`，实测数字见 `docs/bench.md`）

- Canvas：锚点 / 偏移 / HBox / VBox / 布局组
- 字形：内置 5×7 字体 + mask sprite 缓存（按 字形/字体/尺寸/着色策略 去重，跨控件跨帧复用）+ 整屏合批（几何与字形同一批）
- 事件：命中检测 / 按下 / 释放 / 点击 / 悬停，脏标记驱动重绘
- 控件：标题、按钮、进度条、列表、详情面板
- 性能：200 控件 640×360 **5 ms**、320×180 **3 ms**，**整屏总批次 = 1**

Canvas 布局从裁切结果中跳过非有限矩形，命中检测使用同一范围。修正布局后控件可重新绘制和接收事件。独立 `Dispatch` 在矩形少于 ID 时返回 `none`，允许缓存有多余矩形。VM/native 的 Event、Canvas 和 WorldCanvas 共各通过 30 项，VM 与原生 AOT 的无窗口入口结果一致。

在 Apple M4 的原生小基准中，交替运行 4 对各 200 万次有限矩形命中。每轮命中数均为 31996。原实现耗时 15–17 ms，加入完整守卫的初版耗时 25–26 ms，按轴先拒绝无效或未命中范围后为 18–20 ms。这项测量只覆盖命中函数。

## 2. 虚拟列表（native 虚拟化，本轮新增）

照 Unity 项目里那套 virtual list 组件的用法对齐：**数据有多少条都行，只实例化可见行**。

### 2.1 能力面

| 能力 | 说明 |
|---|---|
| 行复用池 | 固定行高与可变行高两种；回收后重填内容，不重新分配控件 |
| 可见区裁剪 | 只对 `[first_visible, last_visible]` 范围做布局与绘制 |
| 百万级条目 | 只保存数据访问器（数据源按索引取），不建全量控件对象 |
| 跳转 | `VlScrollToIndex(vl, i, align)` 支持 `top`、`center`、`bottom` |
| 平滑滚动 | `VlSetVelocity(vl,v)` 设置速度，`VlStep` 应用惯性和边界 |
| 变高行 | 依赖高度缓存（已测高度复用，未测过的高度按预估并回填） |
| 空/短列表 | 条目不足一屏时不出现空白区，滚动条按内容长度隐身 |

列表缩短后按当前条目数计算内容高度，重新布局时撤销被移除行的缓存。列表清空会停止惯性。视口折叠或边界无效时解除可见行绑定，保留滚动位置和复用池。视口恢复后按原位置重新绑定。绘制时行背景裁到视口，文字保留原排版位置并提交视口内的完整字形。

M4 原生 AOT 用百万条固定行高数据复验。以 1920×1080 视口在索引 989000、200、900000、400、999900、20 间跳转。四组各六次在原路径耗时 86–87 ms；直接定位首行后，四组耗时读数均低于 1 ms 的计时分辨率。两版每次占用 50 个复用槽，对齐和可见行计数均一致。VM/native 各通过 9 项。另在 1920×1080 软件离屏检查滚动中的列表和文字，回读 CRC32 为 `1403784336`，视口外变化像素为 0。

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
- 变高行用估计定位未测量区间，布局按实测高度确定可见末行。跳转时测量目标和覆盖视口所需的邻行，再对齐到中部或底部。无效测量保留估计值。未发生变化的行矩形跨帧复用。

变高列表在 M4 通过 13 项 VM 与 13 项 native 回归。原生离屏 1920×1080 关键帧覆盖视口内 281600 个像素，视口外覆盖为零，PNG 像素 CRC32 为 `1768131377`。复用固定行高布局矩形前后，8000 次静止布局的四轮计时由 81–84 ms 降到 73–80 ms。实测范围是软件绘制和布局。
- 惯性/吸附：`vl_step` 内速度 ×0.90 衰减、低于 1 px/帧停住，边界自动吸附；fling 松手后的长距离滑行曲线未单独压测。

## 滚动视图输入与裁切

`ScrollView` 忽略非有限的指针、滚轮和时间输入。有效的滚轮或程序跳转会结束当前拖动，之后到达的旧移动事件不会改写新位置。视口变大使原偏移超出范围时，静止面板仍会回弹。空或无效矩形不会参与裁切或相交判断。

VM/native 各通过 13 项滚动视图测试。独立 AOT 也通过输入交接、惯性和裁切回归。在 M4 的同一原生微基准中，固定偏移 300 px 的静止面板执行一百万次 `SvStep(1.0 / 60.0)`，四次计时由 105–109 ms 降到 23 ms，偏移和速度一致。测量只覆盖滚动状态推进。

## 触控手势

[Gesture](../src/ui/Gesture.wang) 通过 `GestureBegin`、`GestureMove` 和 `GestureEnd` 接收按顺序采集的触点。坐标用像素，时间用同一单调时钟的秒数。`GestureStep` 检测长按，失焦或宿主取消触点时调用 `GestureCancel`。

移动或抬起超出轻点容差，本次手势便失去轻点资格。单指移出后回到原处也不会触发长按。结束双指缩放时，剩余手指从缩放后的当前位置继续拖动。本次按压的轻点和长按保持关闭，直到开始新手势。含非有限坐标或时间的释放只结束对应触点，其他无效样本保持状态。

合成触点回归在 M4 的 VM 和 native 各通过 21 项，独立 AOT 运行相同用例通过。实体触控待验。

同机原生微基准交替运行四组，每组 40 万次按下、长按、拖动和双指缩放序列，均产生 120 万条有效手势。旧实现耗时 279–296 ms，修复后 286–304 ms，中位数由 280 ms 增至 286 ms。测量覆盖手势状态推进。

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('check','tests/Gesture.test.wang','--ownership') 90
Invoke-BeProcess $wang @('test','tests/Gesture.test.wang','--strict') 90
Invoke-BeProcess $wang @('test','tests/Gesture.test.wang','--strict','--native') 90
```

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


## 4. 固定高度虚拟列表：显式 SmoothScrollTo

`VlSmoothScrollTo(vl,index,align,startUs,durationUs)` 为现有 retained-fixed 列表建立一次平滑滚动计划，不创建第二套列表或逐项控件。只支持已通过 `VlRetainedReady` 的固定高度配置；`align` 为 `top` / `center` / `bottom`，索引和目标偏移沿用原有对齐及边界限制。时间由调用者提供，单位为绝对微秒；持续时间为 1–60,000,000 微秒，结束时间先检查 int64 溢出。有效计划停止旧惯性，`Advance(nowUs)` 按绝对进度计算 smoothstep（t²(3−2t)），结束时精确落到目标。调用者独占一个活动计划并保证数据源在单次调用中稳定，不应混用两个计划或模拟线程；同一绝对时间的偏移不依赖中间采样次数。

计划持有原列表的一次引用，`Active/Completed/Cancelled` 分别报告状态；非法创建为三个状态都 false，不改变列表。倒退时间拒绝，本计划仍有效；发现实际源数量、视口位置/尺寸、固定高度、间距、容量限制、缓存或外部偏移/速度改变时取消，不覆盖外部操作。显式 `Cancel()` 不改变当前列表位置。原 `VlScrollToIndex`、`VlSetVelocity`、`VlStep` 及可变高度配置保持原有行为。计划本身无逐帧分配，仍复用原有行控件、可见区与绘制路径；可见区首次扩大时可能增加行池，源标签回调仍可能分配，查询快照也可能创建对象。并非整个 UI 零分配或 FPS/GC 性能结论。

实测：官方 Wang 1.0.11 Apple ARM64、`CWANG=0`，独立 `tests/virtual-smooth-scroll-contract/` strict 10 modules / 289 functions / 35 structs，ownership OK。三个小样本分别通过 Source 3/3 与 native 3/3（6 次实际通过）：同一时刻分区等价、行池预热后的构建数固定为 3、远端/居中/头部与原即时定位相同、倒退时间及外部几何/数量/偏移变化取消。十亿逻辑条目仅创建三个行控件，未分配十亿条数据。首次远端用例的可见首行预期误判了原有间隙规则；修正测试后两种定位均得到首行 999999997，前一行下边界刚好在视口上边界。最初的直接借用写入由 receiver-owned `VlSetVelocity` 委托修正。WBC 首个用例准备阶段拒绝（`E_WBC_INCOMPLETE: mandatory module global initializer cannot be lowered`，零实际执行），未重复。无实际 GUI、GPU、完整旧套件或物理设备验收。
