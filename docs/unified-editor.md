# BlackEngine 原生编辑器

使用 Apple Silicon Full 包时，直接打开 `bootstrap/macos-arm64/bin/Editor`。安装版已包含 Wang、GUI 和字体，详见[桌面发行](desktop-distribution.md)和 [Agent 局部编辑](../editor/docs/agent-local-edit.md)。

下面的 Windows x64 源码开发入口位于仓库根目录。引擎和编辑器共用 `packages/`、`assets/`、`tools/`、`scripts/guard.ps1`。编辑器使用 `editor/src/main.wang`。旧版 Win32 工作台仅通过 `sandbox` 启动。

## 启动

使用 pwsh 7.7+、Git for Windows 和同级 `../wang/target/release/wang.exe`。首次使用或缺少缓存时，从仓库根目录运行 `pwsh -NoProfile -File tools/prepare-gui.ps1`。该步骤依据[清单](../editor/wang.toml)与[锁文件](../editor/wang.lock)准备 [wang-gui v0.6.0](https://github.com/neko233-com/wang-gui/releases/tag/v0.6.0)，无需另行检出同级仓库。日常构建由 `Get-BeGuiRoot` 在本地核验来源、提交、包版本和文件状态。核验失败时会停止，先检查缓存和锁文件，避免覆盖本地修改。

以下命令在仓库根目录运行。已有完整工程且已经编译时，可直接用工程绝对路径运行最后一条命令。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 build-all
$project = Join-Path (Split-Path $PWD.Path) 'MyArena'
pwsh -NoProfile -File ./tools/templates.ps1 -Action Create -Id demo2d -ScenePreset gameplay -Project $project
pwsh -NoProfile -File ./tools/be.ps1 editor $project
```

将 `demo2d` 改为 `demo3d` 并使用新目录即可创建 3D 工程。不提供路径时，启动器读取 `BLACKENGINE_PROJECT` 或显示工程目录选择器。启动器向编辑器传递受信的引擎根目录。打开工程不会自动执行游戏源码。只在可信项目中触发 Play、构建或扩展命令。

`build-all` 顺序生成引擎和原生编辑器。需要发行时，根目录 `scripts/pack.ps1` 组装两者、私有字体、模板和开发工具。一般开发无需运行安装或打包脚本。

## 升级编辑器 GUI 依赖

[editor/wang.toml](../editor/wang.toml) 声明公开的 Git 发布标签，[editor/wang.lock](../editor/wang.lock) 将 `v0.6.0` 固定到 `3843dcc060948529e5e0bdcecee3335727887f89`。编辑器源码检查、原生构建、分发暂存及 macOS Player 的 Metal 场景宿主使用同一份包缓存。编辑器的 BlackEngine Sans、Serif 及许可证来自包内 `fonts/private`。游戏的 [BEF1 字库](font-cook.md) 由 `tools/cook-font.ps1` 从引擎 `assets/fonts` 独立生成。

Editor、构建工具、Player Embed 和微信显示运行时使用同一版 [Wang 1.0.9](https://github.com/neko233-com/wang-mig/releases/tag/v1.0.9)。[版本记录](../editor/wang-release.json) 同时锁定源码提交、宿主归档、可执行文件和 SDK 摘要。升级时一起更新记录、检查小游戏补丁、重建预编译应用和各目标的运行时回执。源码工作区版可通过 `editor/tools/package-arm64.ps1` 打包，发行版使用 `"$WANG_EXE" run tools/be.wang -- pack --target macos-arm64`，只支持 Apple Silicon。

### 项目 Git

**工具 → 项目 Git** 打开独立窗口。左侧显示我的版本，中间是准备暂存的结果，右侧显示传入版本。打开窗口会读取状态。获取、合并、提交和推送由相应按钮发起，推送需要再次点击确认。

- 代码和文本使用三方合并。可编辑中间结果，或把光标放在某一冲突段后选「本段我的」或「本段传入」，最后点击「暂存结果」。
- `.xlsx` 配置在工作簿结构兼容时自动保留两边的独立单元格改动。遇到同一单元格冲突可点击左右两侧选择。布局、样式依赖或公式结构不兼容时可选整份工作簿。
- 图片支持左右预览，音频支持波形对照，通用二进制显示两侧的对象标识。选择一个版本后先在中间查看，再暂存结果。WAV 直接读取波形，压缩音频取决于本机可用解码器。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 git status ./MyGame
pwsh -NoProfile -File ./tools/be.ps1 git fetch ./MyGame
pwsh -NoProfile -File ./tools/be.ps1 git merge ./MyGame origin/main
pwsh -NoProfile -File ./tools/be.ps1 git preview ./MyGame assets/config.xlsx
pwsh -NoProfile -File ./tools/be.ps1 git resolve ./MyGame assets/config.xlsx result $token ./choices.json
pwsh -NoProfile -File ./tools/be.ps1 git commit ./MyGame 'Merge configuration'
pwsh -NoProfile -File ./tools/be.ps1 git push ./MyGame
```

`preview` 返回当前冲突的 `token`。代码结果传一个 UTF-8 文件。Excel 可传从单元格 ID 映射到 `ours`、`theirs` 的 JSON。`resolve` 也接受 `ours` 或 `theirs` 整文件选择。暂存普通文件用 `be git stage PROJECT PATH`。CLI 和窗口都使用系统 Git 与项目已配置的远端。

只在明确升级时执行以下操作。

1. 在 `editor/wang.toml` 将 `gui` 的 `tag` 改为已发布的新版本。
2. 从仓根显式执行 `wang get --update editor`。按仓库进程管理规范可使用下方命令。
3. 核对 `editor/wang.lock` 的仓库地址、标签和完整提交与上游发布一致。确认本地核验通过，运行受影响的增量测试，再一并提交清单和锁文件。

```powershell
. ./scripts/guard.ps1
Invoke-BeProcess (Get-Wang) @('get','--update','editor') 120
pwsh -NoProfile -File ./tools/prepare-gui.ps1
. ./tools/resolve-gui.ps1
Get-BeGuiRoot
```

验证锁文件和 Git 包时，在仓根运行下列命令。双窗口探针会向自己的窗口投递消息，运行时请保持测试窗口可见。PNG 回读保存在 `build/shots/gui/`。编辑器首帧另存到 `build/shots/editor-demo2d.png` 和 `build/shots/editor-demo3d.png`。若最大化客户区不足 1920×1080，首帧命令会尝试使用本显示器上的无边框全高清窗口。常规启动不改变。

```powershell
pwsh -NoProfile -File ./tools/test-gui-lock.ps1
pwsh -NoProfile -File ./tools/test-wang-gui.ps1
pwsh -NoProfile -File ./editor/tests/texdecode.ps1
pwsh -NoProfile -File ./editor/tools/verify-ui-headless.ps1 -Render
pwsh -NoProfile -File ./tools/be.ps1 editor smoke
```

## 工作区

默认使用 [Unity Learn 介绍的 2 by 3 布局](https://learn.unity.com/tutorial/set-up-the-unity-editor)。Scene 与 Game 上下排列，Hierarchy、Project / Console 和 Inspector 各有独立位置。拖动标题、落点轮廓和布局存档参考 [Unity 工作区操作说明](https://docs.unity3d.com/6000.7/Documentation/Manual/CustomizingYourWorkspace.html)。

- 拖动 Scene 至 Game 可上下互换。把任一视图的页签拖到工具列，可将两块视图一起移到另一侧。
- 将工具页签拖到另一工具列可交换位置。Project、Console、Performance、Agent 和 Panels 默认共用一列。窗口过窄时中间列自动上下排列，恢复宽度后恢复列顺序。
- 拖动分隔条调整相邻两列。按 Esc、失去鼠标捕获或切换前台会取消拖动。双击标签或按 Shift+空格切换最大化。
- Layout 提供三份个人存档。可以用 F2 命名，用 Delete 删除。只把布局存到用户配置。外部冲突时保留本窗口的状态并提示用户。
- 右键标签或按 Ctrl+Shift+Space [搜索停靠位置](../editor/docs/layout-groups.md#在工作区移动面板)。用 Ctrl+Alt+Z 和 Ctrl+Alt+Y 独立撤销、重做布局。
- 在 2 by 3 中，将页签拖入另一面板的内容区。边缘会显示分割预览，松手后可在左、右、上、下插入，中央区域交换。举例来说，可以把 Project 放在 Hierarchy 下方，再把 Game 放在 Scene 右侧。拖动分隔条调整比例，Esc 取消。
- 要边看资源边查日志，把 Console 拖到 Inspector 内容区下边缘，再点 Project。按住 Shift 开始拖动可以整组移动。把 Console 拖回 Project 标题左半边或右半边可插在它之前或之后，蓝线标出位置。同组也可这样排序。双击工具页签最大化所在组，Esc 恢复。
- 每个[工具组](../editor/docs/layout-groups.md)独立选择标签。窄栏可用两侧箭头切换隐藏页，更多工具也可从 Window 菜单打开。支持四个固定面板和最多五个工具组。可读取之前的 24 种排列。空间不足时暂时切回常规排列，保留原始分组。当前仅支持同一窗口内停靠，浮窗和跨屏拖放待实现。

## 诊断与回放

按 F8 或从 Window 菜单打开 Live Diagnostics。点 [音频](../editor/docs/audio-monitor.md) 可逐块查看离线混音电平、削波位置、语音队列和设备错误。面板显示当前布局、选中对象、修改状态、相机、模拟、性能样本和控制台计数。可以直接跳到 Console、Profiler 或 Agent。玩家就绪后可以请求暂停、继续或单步，联机仍须通过原有同步检查。Esc 关闭。点击 Copy JSON 才会写入系统剪贴板。

在 Project 搜索 `t:canvas`，打开[空间画布检查器](canvas-assets.md)。单击画面可查询目标控件与局部像素，支持切换正交、透视和前景遮挡。用 F8 的 `canvasPreview` 读取当前参数与命中。在设计器中选择「升级稳定 ID」可保存粒子图层，预览动画并按 UID 跟踪热重载后的选中项。可用 [Signal](../examples/preview/Signal.canvas) 和[验收计划](canvas-testing.md)验证。点击「编辑」在独立草稿中移动控件、调整大小、修改文本和外观。拖动六点手柄调整同级顺序。F8 可切换[硬件绘制](gpu-ui.md)和复制诊断数据。支持[按计划回放](canvas-testing.md)。

[预览与 Headless 工作流](creation-workflows.md) 说明怎样导出相同结构的 2D、3D 快照。离线记录使用测试字体和绘制契约，不能替代独立 GUI 的窗口、GPU 或剪贴板验证。

## 样式与扩展

可选的工程文件 `Editor/theme.css` 使用 UTF-8，最大 48 KiB。在默认 Unity 深色规则之后追加项目规则，保存后在编辑器空闲轮询时生效。解析失败会保留上次成功的样式，删除文件恢复默认主题。规则只影响已接入的标签和按钮。项目工具栏的命令注册、分组及授权见 [BEUI1](../editor/docs/toolbar.md)。

```css
/* 同时更新预设规则使用的色板和圆角 */
:root { --round: 12px; --panel: #1e3558; }
#Scene.tab, #Game.tab { color: var(--scene-ink, #e4f2ff); }
.tab:focus { border-color: #80bdff; border-width: 1px; }
.button.primary { background: #1763ac; color: #fff; }
#Apply.button:hover { background: #267bd0; }
```

纯 Wang 的 [样式模块](../editor/src/Stylesheet.wang) 提供 `unity()` 与 `admin()` 两套预设。任意位置的 `:root` 可以定义颜色和像素变量，后面的块可同类型覆盖前面的值，预设规则会跟随变化。同块重名、类型错误或未知属性会使整次修订失效。支持块注释、逗号分组、单元素的 ID、类和状态组合。可用状态有 hover、active、focus、disabled。样式属性覆盖颜色、背景、边框、圆角和间距。变量缺失时可以使用类型匹配的字面量回退。含预设在内，最多 64 个变量、256 条展开后的选择器规则。

[Flex 模块](../editor/src/Flex.wang) 提供 `toolbar()` 和 `admin()` 示例。构建一次 Box 与 Item，给 `layout` 传入容器矩形。复用每个 Item 的 x、y、w、h，也可把矩形传给嵌套容器。支持反向、换行、百分比、伸缩、最小最大尺寸和两轴对齐。一个容器最多 256 项。这些功能只覆盖 CSS 的一部分。

将 Item 的 `hidden` 设为 true，下一次成功布局会清空几何，跳过该项和它的间隙。恢复时沿用原来的注册位置。`autoStart`、`autoEnd` 在伸缩后、主轴对齐之前按行平分剩余空间，反向排列时方向随之改变。

在项目设置（Ctrl+,）中选择 **Project Overview**，可以查看使用后台管理预设的[工程概览](../editor/src/Dashboard.wang)。四张卡片显示当前工程的窗口、构建平台、应用标识和编辑器偏好。点击卡片或用方向键选择后按 Enter 进入相应页面。进入构建设置不会自动发起构建。Esc 返回工作区。

## 音频检查器

在 Project 输入 `t:wav` 并选择素材。Inspector 会显示单声道或立体声波形，支持双向拖选、滚轮缩放、逐帧调整和选段循环。选择素材时保持静音。详见[音频检查器](../editor/docs/audio-inspector.md)。F8 诊断提供选段、可见范围、索引进度和设备错误。

## 项目面板

按 **F9** 打开扩展面板。默认的“工作区”和“诊断工具”随编辑器提供。可以在 Window 菜单搜索项目面板，拖动 Panels 页签重新停靠整个标签组。方向键 ← / → 切换面板，Tab 或 ↑ / ↓ 选择按钮，Enter 或空格执行，滚轮、Home、End 和翻页键滚动。需要先退出文本编辑或模态对话框。

点击 **编辑面板** 打开[三栏设计器](../editor/docs/panel-designer.md)。拖动控件、编辑中英文文案和绑定，切换宽窄画布，对照工程主题查看实际排版。**+ 音频页** 将 F8 当前采样块显示为左右峰值、会话和设备读数。Ctrl + S 只保存工程的 `Editor/panels.beui`，不写场景或主题。首次保存会从内置面板生成清单。

将[双语示例](../editor/examples/Panels/Editor)的 `panels.beui` 放入工程的 `Editor` 目录即可替换默认面板。主题是独立文件，已有主题请手动合并规则。场景检查面板会随容器宽度重排指标卡，客户区达到 2500 像素时切换配色。解析失败保留最后可读的面板并禁用动作，修复后自动恢复。删除清单会还原默认面板。

- [清单语法和动作范围](../editor/docs/panel-manifest.md)涵盖标题、分组、指标、提示、分隔线和受限命令。清单无法执行工程脚本。
- [网格](../editor/docs/grid.md)支持固定像素、百分比和剩余空间分配。[响应式主题](../editor/docs/responsive-theme.md)说明宽度查询和按钮状态选择器。[主题变量](../editor/docs/style-variables.md)示例演示别名、嵌套回退与多档圆角。
- F8 的 JSON 包含面板总数、加载状态和当前面板标识，便于自动化回放比对。

## 复验

```powershell
pwsh -NoProfile -File ./tools/be.ps1 test tests/EditorLayout.test.wang tests/EditorUi.test.wang
pwsh -NoProfile -File ./scripts/guard.test.ps1
pwsh -NoProfile -File ./tools/test-templates.ps1 -CreateOnly
pwsh -NoProfile -File ./editor/tools/test-editor-contract.ps1 -Units -Matrix
pwsh -NoProfile -File ./tools/be.ps1 editor smoke
pwsh -NoProfile -File ./tools/be.ps1 maintain
```

- 离线契约测试把录制后端与源码放进有租约的临时目录，不会被产品构建导入。它对临时 3D 工程和 2D 游戏模板发送输入，检查主题、概览、命中、选格、撤销和场景完整性。`-Replay` 使用 1920×1080，`-Matrix` 额外覆盖 2560×1440 和 3840×2088。每一组有独立的配置目录。可用 `-TraceDir` 指定新的输出目录，再用 `pwsh -NoProfile -File ./editor/tools/render-ui-frame.ps1 -Trace <文件.tsv> -Output <新文件.png> -ContractFonts` 生成使用系统字体的软件回放图。
- `editor smoke` 需要真实独立 GUI，构建后分别启动临时 2D、3D 工程，检查窗口读回和退出。软件回放无法验证真实字体、GPU 材质、原生子窗口或硬件输入。
- 看护脚本在同一工作区最多同时运行两个命令。常驻入口上限为八小时，保存工作后可重新启动。维护只回收租约已释放、所有权有效、没有链接且超过保留期的缓存。

## 独立制作管理

`build-all` 也编译 [blackengine-PM](../pm/README.md)。单独执行 `pwsh -NoProfile -File ./tools/be.ps1 pm build` 可以在没有原生 GUI 依赖的机器上构建 PM。制作工具分发目录的 `pm/` 包含程序、离线模板和已跟踪的岗位技能。使用 `pwsh -NoProfile -File ./tools/be.ps1 pm open .` 在独立窗口打开当前项目。玩家不需要 PM。

原生编辑器的 `--inspect production` 读取制作账本，`--inspect library` 在此基础上列出项目文件的路径、类别、大小与标签。结果中的 `partial` 标识目录遍历不完整。通过 `--patch production --expect SHA256 --op tag --path assets/map.png --tags 地图,场景` 提交标签变更。更复杂的事务、分页筛选和只读预检由 PM 管道完成。
