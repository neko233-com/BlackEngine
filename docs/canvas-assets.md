# 在编辑器和命令行检查空间 UI

## 从设计稿到运行时

项目的 `assets/` 目录需要先存在。下文用 `be` 表示安装后的原生命令行。在源码目录可直接用 `../wang/target/release/wang run tools/be.wang -- ui` 代替 `be ui`。频繁操作可先执行 `editor build`，复用 `build/source-editor/be`。除显式的 `apply` 与 `reimport-psd` 外，输出使用新文件或目录。一个项目只需一份画布，屏幕、空间预览和编辑器共用它。

1. 在 Project 选中 PSD，点击「导入 PSD」，填写新目录名并确认。也可运行 `be ui import-psd menu.psd Game/assets/Menu`，然后选中 `assets/Menu/screen.canvas`。没有设计稿时运行 `be ui create Game/assets/Home.canvas`。[PSD 支持范围](psd.md)。
2. 在 Inspector 选择编辑。V2 新建文字使用 Label。F2 命名，选择父节点和 RectTransform 锚点，切换可见性。可直接输入简繁中文或英文。预设为 title、heading、body、caption、action、number，也可输入 `serif,26,center,fit`。内置字体为 sans 和 serif，字号 8 到 160，对齐为 left、center、right，溢出策略为 fit、wrap、ellipsis、clip。
3. 用 `be ui inspect Game/assets/Home.canvas` 查看图层 UID、父 UID、按父级解算的矩形、名称、样式和显隐。数值 UID 跨重排保持不变。名称冲突时使用 UID。
4. 将下列数组保存为 `ops.json`。先校验所有操作，成功后才写出完整新画布。位置和尺寸用解算后的父级局部像素。切换 anchor 时默认保留矩形，传入 `"align":true` 将元素对齐到锚点。

```json
[
  {"target":"title","text":"队伍配装","style":"serif,34,left,fit"},
  {"target":3,"text":"42"},
  {"target":"value","text":"42 / 100"},
  {"add":"Label","parent":"root","name":"level","x":48,"y":232,"w":240,"h":40,"text":"LV. 42","style":"heading"},
  {"target":5,"copy":true,"name":"cancel","x":48},
  {"target":9,"text":"取消"}
]
```

```text
be ui patch Game/assets/Home.canvas ops.json Game/assets/Gear.canvas
be ui prefab Game/assets/Home.canvas 5 Game/assets/Confirm.prefab.canvas
be ui instantiate Game/assets/Home.canvas Game/assets/Confirm.prefab.canvas 1 Game/assets/TwoButtons.canvas
be ui profile Game/assets/Gear.canvas Gear.json
be ui render Game/assets/Gear.canvas screen.png --profile Gear.json --lang zh-CN
be ui render Game/assets/Gear.canvas scene.png --world --profile Gear.json --lang zh-TW --scale 125
```

可用 `{"target":4,"parent":0}` 移到根层并保持画布坐标，用 `{"target":5,"remove":true}` 移除整个分支。复制和实例化为子树分配新的 UID，初始位置可与原件重合。预制体只保存分支和资源引用，跨项目使用时需要同时提供对应的资源。

### 富文本与设计稿更新

Label 的文字可直接粘贴多行，Shift+Enter 插入换行。描边与投影可在属性面板开关。编辑分段时按解码后的 Unicode 码点计数，换行计一个字符。下例第一行三个字用 serif，余下部分沿用基础样式。

```json
[{"target":2,"text":"晨雾岛\nMistveil","style":"sans,16,center,fit","rich":"26,1,142034,2,3,2,000000,150;3,serif,24,FFD468"}]
```

rich 第一段的八项依次为行高、描边宽度和颜色、阴影水平及垂直偏移、模糊半径、阴影颜色、阴影透明度。行高 0 使用自动度量。各后续段给出排他终点、字族、字号及颜色，终点必须递增。空字符串清除全部额外样式。用 [PSD 重导入](psd.md) 保留人工或 Agent 的本地覆盖。

### 字体、译文与事件

`profile` 从 V2 画布提取 `be.ui/1` 模板。按 UID 填写 en、zh-CN、zh-TW，中文空值回退到 en。图层可以绑定一个字段和属性，也可以用运行时代码添加其它绑定。以下示例用于初始 Home 画布。省略 `--lang` 时，带 profile 的预览使用系统语言。`--scale` 支持 50 到 200 的字号百分比。渲染报告的 missingGlyphs 和 overflow 统计可见文字缺字和溢出，包含省略的标签。

```json
{"format":"be.ui/1","layers":[
  {"target":2,"en":"Loadout","zh-CN":"队伍配装","zh-TW":"隊伍配裝","style":"title"},
  {"target":3,"field":"hp","property":"value"},
  {"target":4,"field":"hp","property":"text"},
  {"target":5,"action":"gear.confirm"},
  {"target":6,"en":"Confirm","zh-CN":"确定","zh-TW":"確定"}
]}
```

运行时用 `Typography.New()` 创建共享字体表，`Register` 注册宿主信任的 DynamicFont。用 `UiDocument.Open(text,book)` 创建文档。需要图片或模型时，宿主解析项目资源并调用 `BindImage` 和 `BindModel`。在新文档上调用 `UiProfile.Configure(doc,raw,systemLocale)`，检查返回的错误字符串。随后 `doc.Write("hp","42")` 同时更新数值标签和血条，`doc.Language("zh-TW")` 可切换译文。属性支持 text、value、color、visible。color 使用十进制 RGB，visible 接受 0 或 1。

屏幕覆盖层用 `doc.Draw(img)`，输入走 `doc.Pointer` 和 `doc.Key`。先调用 `WorldCanvas.Begin` 或 `BeginOrtho`，设置面板世界坐标或用 `doc.Pin` 限定视口，再用 `doc.Project(frame)` 投影。用 `doc.WorldHit(WorldCanvas.Route(frame,pointer))` 取得相同的动作名。CLI 屏幕图是画布逻辑尺寸，空间预览为 1920×1080。设计器中的 Label、Image、ModelView 使用软件画布，GPU 混合合成器有独立的验证入口。

把[示例](../examples/preview/Station.canvas)放进工程的 `assets/` 目录，在 Project 搜索 `t:canvas`，单击资产。Inspector 会显示一个共用引擎深度缓冲的检查场景。2D 和 3D 工程采用相同的画布格式，预览不会启动玩家、执行工程脚本或写入工程。

## 找出点击被遮挡的位置

1. 单击预览中央的 ACTIVATE BEACON。示例中的按钮编号为 9，所属表面为 1。状态栏显示画布局部坐标。
2. 开启「前景遮挡」，再点相同位置。立柱会挡住按钮中心。此时应提示未命中画布。
3. 切换透视和正交，调节偏航、深度与不透明度。修改视角会清除上一次取样。方向键左右调节偏航，上下和滚轮调整深度，PageUp 与 PageDown 调整不透明度，Home 恢复默认参数。
4. 在 F8 的诊断数据中检查 `canvasPreview`。Inspector 使用 384×216 的离屏目标。它按颜色合并矩形，最多提交 6,144 个预览矩形。复杂画面会将 `sampleStep` 提高到 2 或 4，拾取也使用对应采样点。素材修改后重新载入，解析失败会清除旧画面与旧命中。

检查视角不会写回资产。场景内摆放及游戏事件绑定由宿主处理。设计器可单独开启硬件画布。

## 编辑与热重载

在 Inspector 单击「编辑」，进入空间 UI 设计器。面板、按钮和文本共用同一棵层级树。点击画面按绘制逆序选中最上方元素。文字遮住按钮时，用左侧层级选中父按钮。可用「添加为子级」切换新增位置。复制会把整棵子树追加到同级末尾，默认与原件重叠。删除需要确认，后续行号会变化。跨文件绑定请使用下文的稳定 UID。

- 用行尾的六点手柄拖动图层，放到同级行的上半区或下半区。也可在 Inspector 点击「上移」或「下移」。子元素随父节点一起移动。拖动中用滚轮浏览长列表，Esc 或丢失捕获会取消。首次有效排序需要确认，每次移动占一条撤销记录。设计器会重写文件内父行号。外部按行号引用的旧数据仍需人工核对。
- 拖动选择框移动元素，八个手柄调整大小。选框显示待提交位置，松开时重绘内容。Esc、失焦、丢失捕获或窗口变尺寸取消控件拖动。方向键微调 1 px，按住 Shift 每次 10 px。拖动时可按父级局部坐标吸附到 4 px 网格。
- 滚轮以指针为锚点，支持 1 至 16 倍整数缩放。开启平移工具后拖动画布，点击「适应」恢复自动居中。较大画布的像素不会自动缩小。复杂纹理超出 6144 个矩形时显示采样间隔，编辑仍按原始坐标。
- 点击属性值后直接输入，Enter 提交，Esc 取消。支持十六进制 RGB、位置、尺寸、文本和整张画布的圆角半径。画布分辨率沿用源文件。旧 text 控件只接受可打印 ASCII。
- Ctrl+D 复制，Ctrl+Z / Y 撤销与重做，最多 32 步。Ctrl+S 只保存当前已有的 `.canvas`，保留未编辑行和原换行。保存前校验路径和原文，文件被锁定、损坏或版本不一致时保留草稿。写入使用同目录临时文件与原子替换，协作锁适用于使用同一协议的写入方。
- 工作区定期检查文件时间和大小。磁盘版本变化且没有本地修改、手势、输入框或确认操作时，校验后热重载，重置历史。V2 按 UID 恢复选择，原元素已删除时清空选择。相同时间和大小的覆盖请手动重新载入。关闭脏文档和主动重新载入均需确认。F8 展开诊断，可以复制 JSON。textureHash 来自圆角遮罩前的 RGB 纹理，与窗口截图的摘要不同。

## 保存特效与稳定绑定

打开 [Signal](../examples/preview/Signal.canvas) 可直接试用。在旧画布选择「升级稳定 ID」并确认，首次保存前可撤销升级。保存后仍可撤销 V2 编辑。新增、复制的图层获得独立 UID，重排保留原 UID。宿主保存资产路径和 UID，加载后用 `canvas_asset.resolve(a,key)` 解析行号。返回 −1 时提示缺失引用。不同资产可能有相同的 UID。

在层级中选择粒子，调整颜色、尺寸、运动和混合方式。用上帧、下帧、回到起点或播放查看结果。预览每秒 60 个动画刻度，拖动、输入和等待确认时暂停推进。切换帧不会修改文件或消耗撤销历史。宿主可以用 `canvas_asset.seek(a,tick)` 在 0 到 2147483647 之间直接定位，随后刷新纹理。定位只更新已分配的粒子槽。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 preview canvas ./examples/preview/Signal.canvas tick=0 capture tick=17 capture tick=0 capture
```

## 粒子和控件的顺序

在 Wang 中用 `ui.CanvasAddParticles(sys, layer, parent, canvas.rt_fill(), pool, false)` 把既有粒子池放在指定父级下。位置是节点局部像素中心，尺寸是像素边长，颜色和透明度曲线范围为 0 到 255。业务统一推进模拟，绘制只读池。节点跟随父级显隐和矩形裁剪，不截获指针。用 `ui.CanvasSetSiblingIndex(sys, id, index)` 调整同级顺序，子树随父级移动且节点 ID 保持稳定。图层排序键相同的画布保留插入顺序。

纯色粒子、控件和字形按层级提交。普通混合与不透明几何在图集相同时可连续合批。加色混合使用独立批次，相邻加色粒子仍可合批。普通、加色、普通的重叠序列保持三批。透明度为零的粒子不提交。最后一颗消失后再更新一次世界画布，随后恢复静态纹理复用。顶点、四边形和批次对象按峰值复用，跨帧留存数据请复制值。

在设计器按 F8，选择「使用 GPU」。同一尺寸下修改文字、移动图层、保存和重新载入会复用设备。只有内容或后端变化时才重新绘制。选择「使用 CPU」、更换纹理尺寸或关闭会话会释放当前设备。GPU 出错时清空预览并显示错误，保留草稿。可显式切回 CPU。

从诊断 JSON 的 `render` 读取批次数 `batches` 和四边形数 `quads`。硬件模式另有 `drawCalls`、设备名、会话累计帧数和设备创建次数。上传与读回计数按当前设备统计。参见[硬件画布与逐像素检查](gpu-ui.md)。V2 可把纯色方片发射器保存在画布里。验证见 `tests/CanvasParticles.test.wang`、`tests/UiBatchBlend.test.wang` 和[自动化验收](canvas-testing.md)。

## 对比同一资产的多个视角

在根目录的 pwsh 7.7+ 会话执行。以下命令生成本地 HTML、JSON 和 PNG，输出目录在 `build/previews/` 下。点击报告中的画面可复制探测坐标。报告上的命中值来自生成时的探测点，换位置需要重新执行命令。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 preview canvas ./examples/preview/Station.canvas ortho capture cover=1 capture cover=0 perspective yaw=30 depth=5500 opacity=230 capture
```

Agent 使用相同的参数。下面的命令只向标准输出写两行数据，不生成 HTML、PNG 或持久化报告。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 cui canvas ./examples/preview/Station.canvas 'probe=384,216' capture cover=1 capture
```

每行只含 `hash`、`pixels`、`surface`、`target`、`localX`、`localY`。哈希使用字符串，避免大整数精度损失。没有命中时表面、控件和坐标均为 −1。能看到画布但没有按钮时仅控件为 −1。按命令顺序对应每次采样。

| 参数 | 含义及范围 | 默认 |
| --- | --- | --- |
| `ortho` 或 `perspective` | 正交或透视 | 正交 |
| `yaw` | 偏航角，−75 至 75 度 | 0 |
| `depth` | 相机前方距离，2,000 至 12,000 毫米 | 5,000 |
| `opacity` | 不透明度，0 至 255 | 255 |
| `cover` | 0 隐藏、1 显示测试立柱 | 0 |
| `probe` | 768×432 目标图像素坐标，左上角为 0,0 | 384,216 |
| `capture` | 用当前参数采样。末尾未指定时自动追加 | 单帧 |

参数顺序有效，每次调用最多 256 条指令和 48 帧。采样间隔 500 毫秒只用于报告播放。预览在分辨率不同的目标上有不同的像素中心和哈希，比较时请使用一致的渲染尺寸。

## 资产文件

`BECANVAS1` 使用 UTF-8 无 BOM，字段用制表符分隔，行尾可以用 LF 或 CRLF。当前内置位图字体只支持可打印 ASCII。文件最多 32 KiB，最多 256 个控件。

- 首行依次为 BECANVAS1、纹理宽、高、圆角半径、背景色。范围为 1 至 768 像素宽、1 至 512 像素高，圆角最多为短边一半。
- 控件行依次为种类、父 ID、局部 X、局部 Y、宽、高、RGB、文字。种类为 `panel`、`button` 或 `text`。所有颜色用六位十六进制，不带井号。非文字控件最后一列填 `-`，文字列支持 1 到 96 个可打印字符。
- 按文件顺序从 0 给控件编号，−1 表示画布根节点。只允许引用已经定义的父节点。左上角为局部原点，偏移范围 ±4,096，宽高范围 1 至 4,096。父节点裁剪子节点。全部控件裁剪后累计面积上限为 1,048,576 像素。
- 按钮的文字应单独放在子节点中。默认仅按钮响应点击，文字不抢占命中。调整行顺序后需同步更新父 ID，按钮编号也可能变化。

游戏宿主通过 [canvas_asset.decode(text)](../src/ui/CanvasAsset.wang) 得到 Asset。先检查 `error` 为空，再使用 `panel`。多份实例需要各自设置稳定且唯一的表面 ID。可用 [world.pin](world-canvas.md) 对齐屏幕矩形，或直接设置三维位置、朝向与世界尺寸。宿主负责保存自己的业务 ID 映射和响应按钮。

### BECANVAS2 字段

沿用上述编码、尺寸与父行号规则，扩展行仍受整份文件 32 KiB 的限制。首列版本改为 `BECANVAS2`，表头末尾追加下次可分配的 nextUid，元素第九列是 UID。两者均为无前导零的正整数。nextUid 最大为 2147483647，元素 UID 必须唯一且小于它。可只加第十列锚点，或完整追加第十到第十三列锚点、名称、显示标志和样式。名称不超过 96 个字符，空名称填 `-`，显示填 1，隐藏填 0。Label 文本最多 1024 个字符，默认使用 body 样式，其它组件样式填 `-`。Label 可选第十四列 rich。仅当存在第十四列时，文字中的百分号和换行分别编码为 `%25` 与 `%0A`，旧版字面字符保持原义。PSD 生成的 V2 表头可另带只用于定位基线的修订号，普通画布无需填写。

新增种类 `particles`，用逗号分隔的八项参数替代文字列。例如 `add,24,2,200,0,-32,90,7` 表示 24 颗向上运动的加色粒子。每张画布最多 32 个发射器、1024 个粒子槽。

| 字段 | 含义与范围 |
| --- | --- |
| blend | 普通混合 alpha 或加色 add |
| count | 粒子数 1 到 128 |
| size | 方片边长 1 到 32 px |
| alpha | 不透明度 1 到 255 |
| dx,dy | 每个周期的水平和垂直位移，各为 −4096 到 4096 px |
| period | 循环周期 2 到 3600 刻度 |
| seed | 初始分布种子 0 到 9999 |
