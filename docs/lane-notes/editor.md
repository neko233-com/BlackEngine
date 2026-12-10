# EDITOR lane notes — scene serialization + editor shell + headless runner

本车道交付 BlackEngine 的编辑器层：场景序列化、Unity 风格编辑器外壳、无头脚本运行器。
全部为纯 Wang，不碰 `src/core/*`、`src/render/*`、`src/ui/*`、`src/platform/*`、`src/game/*`、`src/main.wang`；
签名以 `docs/interface-lock.md` 为准。

## 交付文件

- `src/editor/scene_io.wang` — `Scene` + `Camera` 行式序列化：保存 / 加载 / 按 id 查找；save→load→再 save 字节一致。
- `src/editor/editor.wang` — 编辑器外壳：工具栏 / Hierarchy / Inspector / Scene 视口 / Console 五区布局，点选、键盘移动、删除、新建 cube、模式与吸附开关，脏标记合批。
- `src/editor/run_editor.wang` — 无头运行器：脚本化输入序列，落关键帧 PNG，打印耗时、draw call、往返校验结果。
- `src/editor/hot_reload.wang` — 开发期热更状态契约：保留三元组快照 / 逐位校验 / schema 兼容分类 / 回滚记录 / mtime 轮询钩子。
- `src/editor/run_hotreload.wang` — 热更契约无头运行器：accept / reject 场景与 schema 分类表。
- `src/editor/bench_hotreload.wang` — 热更性能基准运行器：单进程 50 轮契约层耗时与分配代理采样。
- `tests/editor_io.test.wang` — 5 个序列化往返用例。
- `tests/editor_layout.test.wang` — 7 个布局 / 交互状态用例。
- `tests/editor_hot_reload.test.wang` — 10 个热更契约用例。
- `docs/hot-reload.md` — 引擎侧热更分叉、职责边界、迁移语义与实测记录。

## 验证记录（本机实跑）

工具链：`C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe`（debug native 构建）。

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\editor\scene_io.wang
# ok: 4 module(s), 108 function(s), 16 struct(s)
& $w check src\editor\editor.wang
# ok: 15 module(s), 231 function(s), 29 struct(s)
& $w check src\editor\run_editor.wang
# ok: 16 module(s), 233 function(s), 29 struct(s)
& $w test . -j 4
```

套件原始汇总行：

```
result: 94 passed, 0 skipped, 0 failed, 94 total
```

本车道 22 个用例（io 5 + layout 7 + hot-reload 10）全部通过。

### Native AOT 构建与运行

```powershell
& $w build-bin src/editor/run_editor.wang --backend native --no-plugins -o build\editor
.\build\editor\blackengine.exe
```

原始 stdout：

```
== editor headless run ==
log[0]: editor ready
log[1]: select Cube
log[2]: color set Cube
log[3]: saved build/scene.wang (681 chars)
log[4]: scene text applied
log[5]: select Cube
scene: entities=4 viewport=300x276
roundtrip: chars=681 byte_identical=true
pass1 rebuild: frame_ms=59 panel_ms=4 viewport_ms=17 draw_calls=1 rebuilt=true triangles=32 drawn=14 pixels=36691
pass2 reuse: frame_ms=42 panel_ms=0 viewport_ms=12 draw_calls=1 rebuilt=false triangles=32 drawn=14 pixels=36691
shot=build/shots/editor.png
```

关键帧：

- 绝对路径：`C:\Users\14170\Desktop\Code\neko233-Projects\BlackEngine\build\shots\editor.png`
- 体积：691678 字节 = **0.66 MB**

截图肉眼可见：顶部工具栏（Play / Step / Save / Load / Snap + 右上 EDIT 徽标），左侧 Hierarchy（Ground / Cube 选中蓝底高亮 / Cube2 / Pyramid），右侧 Inspector（色板 + Pos / Rot / Scl / Visible），中间视口网格地面 + 绿 cube（选中，三轴 gizmo）+ 蓝 cube，底部 Console 日志行。

## 实测数字（本机单帧，debug native）

| 指标 | pass1（面板重建） | pass2（面板复用） |
| --- | --- | --- |
| 整帧耗时 `frame_ms` | 59 ms | 42 ms |
| 面板重建 / 复用 `panel_ms` | 4 ms（rebuilt=true） | 0 ms（rebuilt=false） |
| 视口 3D 渲染 `viewport_ms` | 17 ms | 12 ms |
| draw call `draw_calls` | 1 | 1 |
| 三角形 `triangles` | 32 | 32 |
| 已绘制三角形 `drawn` | 14 | 14 |
| 覆盖像素 `pixels` | 36691 | 36691 |

- 场景往返：681 字符（ASCII 即 681 字节），`byte_identical=true`（解释器与 Cranelift native 均验证）。
- 帧尺寸 640×360；视口矩形 300×276。
- 说明：`frame_ms` = 视口离屏渲染 + 像素拷贝 + 面板合批整段；`panel_ms` 只量面板段。单次测量、debug 构建，Release 会更快；数字用于回归对比，不作为性能承诺。

## 布局常量（`editor.wang`）

- `TOOLBAR_H = 28`，`HIER_W = 160`，`INSP_W = 180`，`CONSOLE_H = 56`。
- 视口 = 帧宽 − 左右侧栏，帧高 − 工具栏 − Console；640×360 下为 300×276。
- 工具栏按钮：Play / Step / Save / Load / Snap，各 72×20；右上模式徽标 EDIT / PLAY。

## 状态（`EditorState`，局部结构体传参，无全局单例）

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `doc` | `Doc`（scene + camera） | 当前场景文档 |
| `selected` | `int64` | 选中实体 id；`-1` 表示无选中 |
| `mode` | `string` | `"edit"` / `"play"` |
| `snap` | `bool` | 网格吸附开关 |
| `snap_step` | `float64` | 吸附步长，0.5 |
| `dirty` | `bool` | 场景已改动脏标记（保存后置 false） |
| `panel_dirty` | `bool` | 面板合批重建标记；false 时复用缓存批次 |
| `active_panel` | `string` | 当前聚焦面板：viewport / hierarchy / inspector / console |
| `logs` | `List<string>` | Console 日志，超过 24 行丢最旧 |

> AOT 约束：Cranelift native 拒绝顶层 `var`，顶层 `let` 持有的可变对象 / List 跨调用不持久化。因此编辑器状态全部装在局部 `EditorState` 里，靠参数传递，不设编辑器单例。

## 键位 / 交互

| 输入 | 动作 |
| --- | --- |
| 鼠标点击工具栏按钮 | Play 切换模式 / Step 单步 / Save 存盘 / Load 读盘 / Snap 切换吸附 |
| 鼠标点击 Hierarchy 行 | 选中对应实体（命中检测走 `ui/event.wang` 的 `dispatch`） |
| `arrow_left` / `arrow_right` | 选中实体沿 X 移动 ±`snap_step` |
| `arrow_up` / `arrow_down` | 选中实体沿 Z 移动 ±`snap_step` |
| `delete` | 删除选中实体，清空选中 |
| `n` | 新建 cube 并选中；有选中时放在选中旁 0.5，否则原点 |
| `space` | 切换 edit / play |
| `g` | 切换吸附开关 |
| `tab` | 循环面板焦点：viewport → hierarchy → inspector → console → viewport |

吸附开启时，移动后的坐标按步长四舍五入取整到网格（`round(v/step)*step`）。

## 视口裁剪

pipeline 只接受整张 Image、没有 sub-rect 参数；本车道不改 `src/render/*`：

1. 按视口矩形尺寸新建离屏 Image，清空背景；
2. `pipeline.render_scene` 渲整张离屏 Image；
3. 在离屏 Image 上叠加网格地面线（XZ ±3 网格）与选中实体三轴 gizmo（X 红 / Y 绿 / Z 蓝）；
4. 逐像素把离屏 Image 拷进主帧视口矩形。

## 序列化格式（`scene_io.wang`）

`\n` 分隔、一行一条记录，`#` 开头为注释。浮点固定 6 位小数，重解析后格式回写同一文本：

```
# BlackEngine scene v1
ambient <f>
light <dx,dy,dz> <color> <intensity> <shadow>
camera <px,py,pz> <tx,ty,tz> <ux,uy,uz> <fov> <near> <far>
entity <id> <name> <kind> <visible> <px,py,pz> <rx,ry,rz> <sx,sy,sz> <albedo>
```

规则：

- `kind`：`cube` / `plane` / `pyramid`；未知值回落 cube。
- `name` 本版本为单个空白分隔 token（不含空格）。
- `albedo` 为打包 RGB int64，与 `scene.Material.albedo` 一致。
- 公开 API：`doc_new` / `doc_to_text` / `doc_from_text` / `doc_save` / `doc_load` / `doc_find` / `io_pack` / `io_unpack` / `entity_mesh` / `fmt_f`。

### 为什么不用 `import json`

json 内置包在 Cranelift native 下的可用性本机未验证；固定行式格式不依赖该内置包，AOT 运行器自包含，往返行为可预测。若后续 json 包在 native 端到端跑通，可新增 JSON 序列化通道，行式格式作为兼容入口保留。

## 与 Unity 的对照

### 一致 / 对齐的部分

- 面板布局：左 Hierarchy、右 Inspector、中间 Scene 视口、底部 Console。
- Play / Step 控制与模式徽标（EDIT / PLAY）。
- 视口内网格地面、选中实体三轴 gizmo。
- Hierarchy 选中高亮，Inspector 跟随选中实体（位置 / 旋转 / 缩放 / 颜色 / 可见性）。
- 吸附开关与吸附步长；删除选中、新建图元。
- Save / Load 工作流与场景脏标记。

### 不同 / 本版本缺失的部分

- **场景为扁平列表**：无父子层级、无场景树缩进、无世界矩阵递推（依赖 core 车道的层级规划）。
- **gizmo 仅展示**：三轴 gizmo 不可拖拽；移动靠方向键，没有 Unity 那种拖动坐标轴 / 手柄的交互。
- **Inspector 只读**：本版本只显示数值，没有拖拽条 / 数字输入框等可编辑控件。
- **Play 模式不跑模拟**：切换只改模式标记与徽标；没有游戏循环、动画、物理或脚本调度。
- **自定义文本格式**：不是 `.unity` / YAML / 序列化二进制；无 Prefab、无资产数据库、无多选。
- **无头运行**：除脚本化输入序列外，未接宿主窗口与真实事件循环；平台层只做 soft 状态。
- **面板文字每帧单独绘制**：背景矩形走 BatchBuilder 合批，文字行逐帧 `draw_text`；本版本未做文字批次缓存。
- **阴影**：`casts_shadow` 标志随场景存盘；本车道不实现阴影投射，实际光照由 render 车道管线决定。

## 测试覆盖

`editor_io.test.wang`：

- 往返字节一致（负位置、负旋转、非整数缩放均覆盖）。
- 实体字段存活：name / position / rotation / scale / albedo / visible。
- 相机与光源存活：position / fov / near / far / intensity / shadow / color / ambient。
- 颜色打包 / 解包稳定。
- 未知 kind 回落 cube（顶点数 24）。

`editor_layout.test.wang`：

- 新建编辑器默认状态（edit、吸附开、无选中、步长 0.5）。
- 新建 cube 自动选中新实体。
- 移动按 0.5 网格吸附。
- 删除选中后实体移除且选中清空。
- Play / Snap 切换。
- Tab 循环面板焦点。
- 视口矩形填满中间区域。

## 开发期热重载（dev 路径）

设计与 API 见 `docs/hot-reload.md`。要点：

- **分叉**：编辑器 / 开发期走 VM + `.wanglib` 整包装载换装；发布 Cranelift native 不支持热更，性能优先。
- **职责**：Wang 层无 spawn / 运行时装库内置入口（已核对内置表）；编译→装载由宿主 / CLI watcher（`wang run -w`）拥有，引擎 `hot_reload.wang` 只做状态快照、逐位校验、schema 兼容分类、回滚记录与轮询钩子。
- **保留三元组**：`px/py/pz`（float64 三项都比）、`score`（int）、`entity_count`（int）。
- **迁移**：同名同类型保留；新增字段零值 / `@default`；删除字段打 dropped 记；类型不兼容整包拒绝；改名保守拒绝。

### 实测（本机 debug 构建）

- 引擎契约单测 10 个通过；全量套件 `result: 94 passed, 0 skipped, 0 failed, 94 total`。
- 单次真实换装：一次改动 → 一次 `published new program`，重建 + 发布约 **4–5 ms**；换装后三元组 `px=-1.2, py=0.5, pz=0.3, score=10, entity_count=4` 未被重置。
- 不兼容换装（`score` int→string）拒绝文本：

```
[wang] hot-swap rejected: `score`: expected string, found int; old module kept serving
```

  拒绝后旧模块继续输出旧值，进程存活。

### 批量循环复测（50 次实测，debug 构建）

**端到端真实换装**（宿主 watcher，同一前台子进程，50 轮）：

- 发布 **50 / 50**，拒绝 **0**，进程未崩。
- 延迟（ms）：min 4 / P50 5 / P99 7 / max 7；分布 4×6、5×21、6×18、7×5。
- RSS（MB）：WorkingSet r10 13.68 / r20 13.89 / r30 13.90 / r40 13.92 / r50 13.92；Private 3.34 / 3.62 / 3.62 / 3.64 / 3.64。末两点持平，未见单调增长。
- 状态保留：末轮心跳 `score=10 entities=4`，未重置。

**引擎契约层**（`bench_hotreload.wang` 单进程内）：50 轮 × 内层 500 次，accept=25000 reject=0；每轮内层块 P50 242 ms / P99 341 ms；累计快照对象 10000→50000，`gc.collect()` 回收 0（局部对象引用计数即时释放，无循环残留）。

**复测踩坑**：首轮 harness 用 temp + `Move-Item`，文件改名瞬间缺失，watcher 轮询读到 `cannot open ... os error 2`，4 轮漏触发（46/50）；直写原文件后 50/50。漏触发判为 harness 文件写竞态，**非装载器缺陷**——旧模块持续服务、无拒绝、无崩溃。

补充：`bench_hotreload.wang` 是性能基准运行器，不是 `*.test.wang`；契约断言仍由 `tests/editor_hot_reload.test.wang` 覆盖。

## 未做 / 受限项

- **[planned] 可编辑 Inspector**：输入框、拖拽条、颜色拾取器；当前只读展示。
- **[planned] 变换手柄交互**：gizmo 拖动平移 / 旋转 / 缩放，替代方向键。
- **[planned] 场景层级**：父子节点、嵌套缩进、世界矩阵。
- **[planned] Play 模拟**：模式切换后驱动游戏逻辑 / 动画 / 物理步进。
- **[planned] 资产与 Prefab**：预制体、资产库、多选与批量编辑。
- **[planned] 编辑器内重装入口**：当前编译→装载由 CLI watcher 完成，编辑器 UI 未接"重新加载脚本"按钮；连续拒绝熔断记录已留位，宿主动作未接。
- **[实测] 批量热更稳定性**：50 次换装不崩、RSS 不单调增长、P50/P99 已采（见上节）；样本为 debug 本机单进程，release / 多轮长跑未测。
- **[partial] 真实窗口事件**：点选 / 键盘目前由脚本序列调用；宿主窗口 `platform_open` / 事件轮询在本车道未端到端接线（platform 车道状态为准）。
- **[blocked] 宿主 FFI**：未使用任何 `extern` / DLL import，符合仓库硬约束。

## 工具链侧改动记录（wang 仓库，非 BlackEngine Wang 文件）

为在本机打通 Cranelift native 往返与链接，过程中在 wang 工具链仓补齐了若干编译 / 运行缺口；这些改动不在 BlackEngine 交付文件内，列此备查：

- `crates/wang-aot/src/runtime_types.c`：`wang_str_to_f64` 重写为独立解析符号 / 整数 / 小数，修“无整数部分的负小数”（如 `-0.395`）符号位随 i64=0 丢失的问题；改后需重跑 `scripts/build-aot-runtime.ps1` 重新生成内嵌 `.obj` 并重建 CLI，改动才进 native exe。
- `crates/wang-aot/src/linker/coff.rs`：`.reloc` 段预留从 0x400 加到 0x4000，避免 reloc 撑爆与 `.idata` 重叠。
- `crates/wang-core/src/checker.rs` / `value.rs` / `interp.rs`、`crates/wang-aot/src/lib.rs` / `builtins.rs`：补齐 Bytes / MemView 类型在类型检查、求值、AOT 编译与方法分派上的最小机械分支。

以上为工具链在途改动，是否合入由工具链维护者决定；本车道 BlackEngine 源码不依赖对这些缺口的绕行。

## 其他车道边界

- `src/core/*`（bmath / scene）、`src/render/*`（pipeline / raster）、`src/ui/*`（batch / event / text / widgets / canvas）、`src/platform/*`、`src/game/*` 由对应车道拥有；本车道只按冻结签名调用，不改其实现。
- 未新增 CI、未 git commit / push。
