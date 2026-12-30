# BlackEngine — interface lock & lane ownership

The checkout CLI is `tools/be.wang`. Use `be impact`, `be test`, `be unit`, `be stage --out DIR`, `be verify --out DIR`, `be accept DIR --demos` and `be pack --out DIR`. `be installer manifest|verify|cli` produces canonical `wang-pc-installer-manifest/1` text from an explicit payload directory and bridges to the externally pinned `wang-pc-installer` read-only dry-run CLI. Native `be player wechat|douyin PROJECT [OUT]` exports 2D projects through the Web SDK and Node. The installation CLI remains separate from checkout-only build and test operations.

Frozen contract for parallel lanes. **Do not change a signature here without editing this file in the same commit.**

### 内置 UI、分层设计稿与字体

- `CanvasDock.Layout.Arrange` 与 `Drag` 管理四栏边界。Scene、Hierarchy、Project、Inspector 共享分隔位置。Project 通过 `CanvasProject.View.Open/Refresh/Select/Selected` 管理一层目录快照。Inspector 通过 `CanvasInspectorPanel.Panel.Event` 提交有效属性更改；可选默认启用的 `CanvasAutoReferences.AutoReferenceComp`（`Ready`、`Sync`、`Edit`、`Assign`、`Replace`、`SetKey`、`Browse`、`Code`）把稳定 UID → 别名绑定经 `CanvasDraft.SetReferences` 以 `ar1|` 持久化在 V2 表头，`CanvasReferenceMap.Data/Valid/Read/Put` 负责读写校验，生成可复制的 Wang 引用代码。Rect Transform 的 Unity 风格 Anchor Presets 弹窗与 All / Rect Transform / Component / AutoReferenceComp / Canvas 标签共用同一检查器状态。
- `CanvasDraft.ResizeCanvas(d,w,h)` 只修改 V2 表头，尺寸上限为每轴 2048、总面积 2073600。原 V1 限制不变。`CanvasGeometry.ZoomPercent` 报告实际倍率，拖放坐标使用 `LocalX/Y`，投影边界使用 `ScreenX/Y`。开启 preciseFit 后允许非整数缩放。

- Project 通过 `Browser.PreviewCanvas()` 请求单击预览，通过激活事件打开画布。`Browser.UiAssets(root,folder)` 只列当前目录的子目录、PNG 和 UI 预制体。`PanelStorage.UiPrefabBody(name)` 生成铺满画布的单个根节点，`SaveNewPrefab(root,folder,name,text)` 使用独占创建，`CanEditCanvas` 检查是否可写。
- `CanvasAnchors.Get(d)`、`Value(d,id)`、`Set(d,id,value,zh)` 处理 posX、posY、posZ 和拉伸边距。`Preset(d,key,mode,shift,alt,zh)` 与 `Click(d,key,shift,alt,originalW,originalH,zh)` 将矩形、锚点和轴心作为一次操作提交。Click 的两位 key 允许单轴用 - 表示保持原值，尺寸取自打开预设时的选择。`CanvasRecipe.Inspect` 的 V2 元素附带 `rectTransform`，`Patch` 支持同一对象，原有 x、y、w、h 仍为父级左上角局部像素。
- `CanvasDesigner.Session.EventWithModifiers(v,zh,shift,alt)` 用于回放与原生按下事件相同的锚点操作。预览速度 `View.rate` 以 0.25 倍为单位，取 1、2、4、8，默认 4。
- `CanvasGeometry.View.DragModified(x,y,grid,guides,shift,alt)` 在按下时的矩形上计算锁轴移动、等比缩放和围绕轴心缩放。原有 `Drag` 保留原参数。macOS 的 `Pointer.WindowLeft(v)` 只接受定向到该窗口的左键按下、拖动和释放事件。英文交互验收使用 `be ui verify-input`。
- `CanvasInspectorPanel.Panel.rectCopy` 只在设计器会话内传递四个偏移及预设和深度。菜单事件 `rect:reset`、`rect:copy` 和 `rect:paste` 只针对单选 V2 对象。
- `CanvasDesignerView.Footer(v,u,d,g,zh)` 在场景工具之后绘制悬停提示。场景和预制体共用 `Chrome.PanGlyph`、`FocusGlyph` 和 `SnapGlyph`，绘制函数不改变命中区域。
- `CanvasHierarchy.Zone`、`CanDrop` 和 `Drop` 统一拖动预览与提交的目标判定。`CanvasGeometry.Focus(g,d)` 定位所选对象。`CanvasObjects.Create` 按父节点建立命名子对象，Button 和 Text 一次插入。`CanvasDesigner.Session.Event` 提交后才允许启用中的自动保存，预览拖动不写文件。

- `FontLibrary.Decode(bytes)` 读取 be.fonts/1。清单声明项目字族、地区文件、回退顺序、共享样式及效果。文件由宿主提供的 `Typography.Source.Fetch(name,language,remaining)` 按需读取。`Book.Defer` 延迟装载，`Register` 保持常驻。可通过 `LimitBytes`、`DynamicFont.Budget` 和 `ClearGlyphs` 配置或清理缓存。
- `UiDocument.OpenProject(body,manifest,language)` 在游戏资源目录下按需使用字体。`Shared(asset,renderer)` 复用 TextRenderer。`Effect`、`Stroke` 和 `Shadow` 调整文字效果，`Translation` 补充语言，`Metrics` 报告当前可见排版，`Solid` 按标签生成实体网格。保留旧四段样式，八段规格另带字距、行高、kern、liga。字族栈用竖线分隔。
- `DistanceFont.Default()` 延迟分配 R8 图集，纹理按固定步长和实际行数增长。`VectorText3D.FromBook(book,key)` 共享同一字体选择和字形排版。使用 `BuildStyled` 构建实体字，`Frame` 可为旋转后的网格配置预览相机。`WorldCanvas.Surface.smooth` 只改变颜色采样。详见[字体工作流](dynamic-font.md)。

- `PsdReader` 的 Layer 带有 persistent、masked 和 style，`PsdText` 解析分段文字，`PsdEffects` 烘焙像素层效果。Label 的可选第十四列由 `RichLabel.ValidSpec` 校验。运行时调用 `Document.RichText(key,extra)`，编辑器使用 `CanvasDraft.SetRich(d,extra)`。多行内容只在扩展行转义百分号与换行。
- `CanvasImport.Reimport(input,destination)` 对照不可变基线、现行画布和新 PSD 合并，`Upgrade(input,destination,original)` 支持无修订号的旧资产。V2 表头可附加 r 与 12 位小写十六进制字符组成的修订号。按上次源值保留本地改动，孤立节点保留 UID。写入流程和回退见 [PSD 导入](psd.md)。

- `CanvasAsset.Decode(text)` 保留 V1 和 V2 原有列数。V2 可追加第 10 到 13 列锚点、图层名、显隐和文字样式。`Asset.names/styles/kinds` 与行号一一对应。`Label` 由宿主用 `UiDocument.Sync()` 发布，`CanvasSystem.BindImage` 接受 image 与 text 节点。
- `Typography.New()` 创建字体表。宿主用 `Register(alias,font)` 注册可信字库，用 `Define(name,spec)` 和 `Scale(percent)` 配置样式与字号。`UiDocument.Open(text,book)` 和 `Attach(asset,book)` 持有画布和字体。用 `Find(name)`、`Id(uid)` 定位。屏幕用 `Draw(image)`，场景用 `Project(frame)`。可选的 `Pin(frame,x,y,w,h,depth)` 在指定视口内等比居中。多块面板共用同一世界帧时，宿主分配各自不同的 `panel.id`。
- `UiProfile.Template(asset)` 输出 be.ui/1 JSON。`UiProfile.Configure(document,bytes,language)` 在新文档上验证全部图层后绑定语言、样式、按钮动作和字段。空字符串表示成功。更新用 `Document.Write(field,value)` 和 `Language(code)`。
- `LayoutGroup.New(sys,layer,parent,mode)` 支持 horizontal、vertical 和 grid。`Navigation.New(sys)` 管理页面和模态栈，调用 `CanvasSystem.SetInputRoot(id)` 限制输入，−1 解除限制。`InScope(id)` 使用已解算层级。`CollectionView.New(sys,layer,parent,rt,columns,rowHeight,gap)` 的 Source 必须实现 Count、Key、Index、Label 和 Icon。Key 在当前视图内唯一，Index 为其逆映射。
- `Sprite2D.Png(bytes)` 和 `Rgba(w,h,bytes)` 创建图集。`Actor(atlas)` 使用整数刻度，`Attach` 绑定画布，`Sync` 发布姿态，`Pick` 依据裁剪和像素透明度选取。
- `PsdReader.Read(bytes)` 与 `PsdCanvas.Convert(document,folder)` 只处理内存。显式调用 `CanvasImport.Import(input,destination)` 才发布。编辑器用 `CanvasImport.New().Start(root,source,folder)` 和 `Finish()` 异步执行。`Host.NewPrivateDirectory`、`ExclusiveBlob`、`PublishDirectory`、`RemoveStageEntry` 只用于校验后的私有暂存与无覆盖发布。
- `CanvasDraft.Details(d,name,shown,style)` 是一次编辑事务。`CanvasModels.BindCached(a,root,fonts)` 使用会话级字体缓存。`CanvasRecipe.Inspect(d)` 与 `Patch(text,bytes)` 复用设计器的选中、锚点与分支操作。[CLI 工作流](canvas-assets.md)中 patch 写新文件，apply 需要当前文档的 revision，reimport-psd 通过修订目录发布资源并比较原文后替换画布。

### Windows 编辑器与预览

- 通过 `StudioNew`、`ViewNew`、`TreeNew`、`RegistryNew`、`PanelNew` 和 `TargetsNew` 创建工作区及其共享存储。保持这些工厂和模块级函数签名。控件、节点和命令查询返回实时句柄，调用方不要替换底层集合。移除扩展时旧命令的 owner 归零。
- `Shortcuts.ContextNew` 在提交时复制场景和变体列表。后续编辑列表不会更改已提交的构建顺序。
- `pwsh -NoProfile -File ./tools/check-ownership.ps1` 单独严格检查窗口、绘制、预览、Desktop 和对应测试入口。可用 `-File` 指定其他 Wang 文件。

### 引擎所有权与独立测试

- 在仓库根目录运行 `pwsh -NoProfile -File ./tools/check-ownership.ps1 -Engine`。它按文件检查整个 `src/`，包括当前程序没有调用的导出函数。加上 `-Packages` 同时检查各库源码、可选玩法示例和组合库用例。首次使用请先通过 `wang get` 准备对应清单锁定的依赖。无参数时只检查 Windows 和 Tween 的重点入口。
- 保留已有的模块级函数签名。可变容器由所属对象的方法写入。使用 `PlayerOpenSized`、`WorldNew`、`NewPlayer`、`StackNew` 等工厂初始化内部存储。直接写对象字面量的调用方需改用对应工厂。不要直接替换工厂持有的共享容器。对象内部布局有变动，使用旧编译产物的项目需要重建。
- 帧同步在提交时复制输入和快照值。场景热更新把路径、预制体和版本作为一条记录替换。皮肤优先级调整使用原地交换，保留用户覆盖层。已有场景和存档的磁盘格式不变。
- `be test OfficialLibraries SharedLibraries` 在独立目录中使用 `tests/wang.toml` 和仓库内的库源码。发布包自身的 `wang.toml` 与 `wang.lock` 仍决定其独立构建时的依赖。`be test SceneFormat` 会为本次测试生成配对的 BE2 和 BEM3 数据。
- 开发环境使用全局 Wang，显式 `WANG_EXE` 优先。源码和模板直接使用 `const`、`var` 和 PascalCase 注解。编辑器、示例、可选包和新建工程共用一份 GUI 来源、版本与提交。运行 `be update-gui` 查询官方稳定 Release 并核验标签和兼容性。离线使用 `be prepare-gui --offline` 和 `be gui check`。
- 源码版 `be editor build` 输出 `build/source-editor/`。CLI 在启动时核对工具清单。安装版使用固定哈希的发行工具链，或显式预览包中的 `wang.delivery=bundled`。后者核对程序、宿主库、运行时清单和完整安装清单，不依赖用户的 PATH 或项目配置。
- `--startup-check` 返回 `mode=project-hub`、空项目路径和 `created=false`。 `ProjectLocator.Resolve` 支持目录、`project.toml` 和 `blackengine.project.json`。新建引擎工程的 TOML 在 `[project]` 下以 `manifest` 指向同目录 JSON。打开时只校验数据。历史最多保存 32 个去重项目，移除历史不会删除文件。
- `Vcs.Registry` 通过 `Vcs.Provider` 识别项目和可执行操作。原生 CLI 用 `be vcs providers`、`be vcs status PROJECT` 和 `be vcs --provider git ACTION PROJECT`，旧 `be git` 入口仍可使用。差异、暂存和提交区分工作区与索引，合并冲突在应用前检查版本。
- 2D UI 画布支持同级多选、整组拖动、复制、六向对齐和等间距分布。G 切换边缘和中心吸附，Shift 锁定主方向，Ctrl 临时关闭吸附。组操作是单个撤销步骤。场景视图 `Navigation.ZoomAt` 保持指针锚点，`FrameAll` 取景全部对象，F 和 Shift+F 按选择边界取景。
- 代码窗口使用当前 Wang 词法和增量高亮，支持 Ctrl+Space 片段与 Ctrl+G 行列定位。`CodeFiles.Location` 增加 endLine、endColumn 和 message。仅允许跳转到工程 Editor/ 内受支持的脚本。
- `DesktopEffects.Bind(entry,features)`、`NativeBuild.BindConsole` 和 `WebExport.BindParticles` 在引擎模板中生成现行语法。macOS、Android 和 iOS 的 `project_create` 返回 `NativePlayerSession`，用 `session.game` 访问游戏对象。帧、精灵和 Live2D 数据通过独立所有权输出，已有宿主接口的函数名和参数数目不变。Windows 和 Linux 保留直接会话。
- 画布的 `CanvasRouteKey(sys,token)` 接收单次按键，方向键移动焦点，Tab 和 Shift+Tab 循环遍历，Home 和 End 跳至两端，Enter 和 Space 激活，Escape 清除焦点。`CanvasFocused(sys)` 无焦点时返回 -1。指针按下和释放须落在同一目标上。滚动视图的 `SvKey(sv,token,line)` 返回是否处理按键。
- `CanvasSystem.EnableScroll(id)` 启用子树滚动和裁剪，`ScrollAt(x,y,dx,dy)` 根据命中层级分发滚轮。`CancelPress()` 取消手势，`BuildMarks()` 复用焦点框与滚动条几何。Game 视图中的 ScrollRect 自动启用。日期弹窗支持方向键按日和按周移动。
- `TilemapDrawCamera(tm,b,view,port)` 将世界区域映射到屏幕视口。`TilemapPickCamera(tm,view,port,sx,sy,hit)` 在相同的像素边界上由上向下拾取，复用调用方的 `TileHit`。未命中时层号与格子坐标均为 -1。
- `CameraBrain.boom.AddBox(a,b)` 登记世界空间障碍并返回索引。更新 `boxes` 中的边界或 `enabled` 控制动态遮挡。镜头混合后应用 `radius` 留白和 `return_speed` 复位速度，瞬移后可调用 `boom.Reset()`。
- 调用 `brain.BindScene(world)` 和 `brain.Track(cameraId,entityId)` 跟随稳定实体，`brain.FrameTarget(cameraId,aspect,fill)` 按角色部件进行透视取景。用 `brain.Advance(dt)` 更新 `brain.out`，`blend_style="orbit"` 使用环绕过渡。组件调用 `TrackScene` 并随注册表推进，从 `RenderCamera()` 读取镜头。

- demo3d 模板的 `Session.SetFirstTargetPosition(x, z)` 接收世界坐标，只更新尚未拾取的第一个目标。双人示例先限制移动范围，再调用该方法。没有目标、已拾取或重开时不叠加移动。
### 桌面发行与编译器

- `be player TARGET PROJECT [NEW_DIRECTORY]` 与 `be build TARGET PROJECT [NEW_DIRECTORY]` 共用 Wang 导出器。TARGET 接受 web、apk、android、aab 和 ios。成功返回 `ok`、`target` 和 `output`，Android 额外返回 `signing=development`。失败不发布半成品。下载中心的 `web`、`android`、`ios` 由 `platforms/runtime.lock.json` 绑定压缩包及每个运行库的 SHA-256。

- Full 根目录的原生 `be` 由 `editor/src/BeCli.wang` 构建。支持 `new DIR`、`template init demo2d|demo3d DIR`、`check PROJECT` 和 `build PROJECT [NEW_DIRECTORY]`。下载中心与 Agent 使用 `be download list|status|install|reinstall|uninstall [ID ...]`，返回 `be.downloads/1` 及逐项状态。已移除旧命令前缀。下载中心不提供或检测 PowerShell。移动 ZIP 不属于桌面文件清单。

- `tools/desktop-distribution.ps1` 和 `scripts/pack-universal.ps1` 只支持 `Full`。安装版通过 `be platform list|status|install` 管理构建环境，返回 `be.platform-setup/1`。使用 `be player TARGET PROJECT [OUT]` 构建当前项目，默认输出到项目下的新目录。Windows Full 的 `InstalledStartup.ForwardWindow(root)` 在无参数启动时转交已验证的规范入口。
- `be wang status|download|verify` 和 `be compiler status|download|verify` 操作当前目标的固定编译器缓存，返回 `installed`、`version`、`target`、`wangExe`、`source`、`cacheHit`、`sha256`。新桌面清单的 `wang.delivery` 为 `release`，`gui` 指向随包源码压缩包。旧版离线清单仍按原方式校验。

### Live2D 可选库

- `be package status|enable|disable PROJECT live2d` 返回 `be.package-state/1`。仅 enable 接受可选的 `--model assets/NAME.model3.json`。默认关闭。受管依赖固定为 `vendor/BlackEngine-Live2D`。项目只显式启用一次，后续按实际导入裁剪 Wang 模块。
- `be live2d render PROJECT NEW.png`、`preview PROJECT`、`export PROJECT NEW_DIRECTORY` 和 `runtime PROJECT` 仅用于已启用项目。 `Native.Open(library,data,textures)` 持有对齐的模型内存，`Actor.Apply/Close` 更新并释放。 `Live2DGL.New()` 创建当前上下文的渲染器，`AddTexture/Draw/Pixels/Close` 负责纹理、提交、离屏读回和释放。 Web 入口 `openLive2D(canvas,{core,source,signal})` 默认使用本地 Purism Core。L2D1 包含小端 u32 表长度、be.live2d/1 UTF-8 文件表和依序排列的原始数据，模型声明排第一。

### Game 预览与对象快捷键

- `src/ui/DateTimePicker.wang` 的 `Picker.Begin(mode,value,low,high)` 接收本地公历整数 YYYYMMDDhhmm，`Month`、`Day`、`Minutes` 修改草稿，`Finish(accept)` 返回已提交的值是否改变。GameObject 的 `SetValue(n)` 和 `Value()` 使用整数。Play 请求在偏移 40、48 写入 int64 句柄与控件值，句柄 0 表示没有输入。同一控件只保留最新未消费值。
- Scene 编辑态扩展入口优先选用 `Editor/Gizmos.wang`，否则使用工程的 gameplay 入口。仅显式信任并启用本次预览后加载。签名为 `pub fn OnDrawGizmos(g:G.Context)`、`pub fn OnDrawGizmosSelected(g:G.Context)`，G 是内置 `core/Gizmos.wang` 或 `core/Debug.wang` 的别名。两个回调均可选，精确多选只触发选区内对象的 Selected，两个回调从所有 Player 构建中剔除。见[编辑态绘制](../editor/docs/desktop-review.md#不进入-play-也能绘制-gizmos)。
- [SceneGizmos](../editor/src/SceneGizmos.wang) 使用独立的 12 MiB `PlayWire.ScenePort()` 和单请求握手。请求依次为 int64 采样序号、毫秒数、记录数，随后每项为 ID、名称、类型三个 UTF-8 字符串，int64 层、选中标志和 15 个 float64（世界位置、世界缩放、行优先旋转矩阵）。应答仅含绘制段。原 Play 端口仍为 1 MiB，格式不变。
- [Debug.Batch](../src/core/Debug.wang) 的 `BeginFrame(ticks)` 清除临时记录并按 tick 递减寿命。Play 组件表后可追加绘制数及每条 64 字节记录，含六个 float64、int64 RGB24、int64 类型。类型 0 为调试线，1 为技能线，2 为世界标签，3 为屏幕文本。后两种紧接 PlayWire UTF-8 字符串。旧工程可省略整个尾段。分组开关及清除只影响调试记录。
- 独立 3D Player 的可选 `project_hud_open(now:int64)` 和 `project_hud(session,hud,packet:int64)->string` 与 gameplay 共用 VM，保持原 68 值 ABI。见 [PlayerHud.Pack](../src/runtime/PlayerHud.wang)。低至高依次为 y+1、x+1、高、宽，每项 14 位，点击为零表示无输入。其余高位为语言，0 英语、1 简中、2 繁中。输出每行 7 个 TSV 字段，Q 矩形、T 文字、L 线、H 命中区。动态 UI 用正句柄，场景 UI 在视图内部使用负句柄。Button 的 SetValue/Value 与 Label 分离。
- `tools/player.ps1 -Development` 显式启用开发绘制。默认构建在临时副本按 Wang AST 移除内置 Debug 调用，保持 `New`、`Enabled`、技能线和组件类型可用。内置依赖在模块清单使用独立的 `src/builtin/` 文件白名单。自带模块仍受项目清单约束。
- `src/game/SkillIndicator.wang` 的 `Configure(kind,reach,radius,inner,width,degrees)`、`Aim(x,z,targetX,targetZ)`、`Contains(x,z)` 和 `Draw(batch,y,color)` 共用 XZ 平面几何，kind 为 circle、ring、cone 或 line。`src/editor/TextureCreator.wang` 的 `Recipe.Sample(x,y,size)` 返回 RRGGBBAA，`Encode()` 返回 RGBA PNG。参见[编辑器工具](../editor/docs/desktop-review.md#debug-和技能指示器)。

- `Workspace.State.TickSolo(v) -> bool` 在已信任的 3D 单人 Play 会话中处理启动、暂停、单步和停止。`PlaySession.Frame.Bind(rows)` 持有独立显示节点，`Present()` 在绘制各面板前发布同一帧的位姿、UI 和组件，点击复用已显示的数据。场景项按源 ID 解析，动态项按本次会话的 `@handle` 解析。
- [GameObject.World](../src/core/GameObject.wang) 的 `Spawn(name,kind,parent) -> int64` 返回递增句柄，0 表示失败。父句柄 0 为根，子级必须与父级同属 3D 或 UI。`Alive(handle)`、`Get(handle)`、`Destroy(handle)` 管理生命周期。销毁会移除整支及其组件。`Attach(c)`、`Detach(handle,kind)` 复用 ComponentRegistry。接入约定见[运行时实例](../editor/docs/desktop-review.md#运行时实例)。
- 编辑器专用的 `PlayWire.Port` 在 1 MiB 共享区交换请求序号、应答序号、停止标记、步数和输入（偏移 0、4、8、12、16 的 int32）、心跳（偏移 24 的 int64）、有效数据末尾（偏移 32 的 int64）及 68 个 float64（偏移 64）。从偏移 608 开始是对象表和组件表，数量、句柄、字符串字节长度均为 int64，UTF-8 按 8 字节补齐。每帧最多 4096 个对象、16384 个挂载组件，每组件最多 256 个数值属性，单字符串最多 512 字节，总容量同时生效。一次仅一条未确认请求，`RuntimeObjects.Live.Receive` 校验后写入后台缓冲。正式 Player 无此依赖。
- `Workspace.State.ObjectShortcut(v,ctrl,shift,alt) -> bool` 处理编辑器的选取和创建。鼠标修饰键来自当次指针采样。`Scene.PickGame` 对主相机或分槽预览执行单像素 ID 拾取。`CanvasDesigner.Session.QuickPick(v)` 和 `CanvasGeometry.HitBelow(g,x,y,previous)` 按裁剪后的绘制顺序轮选。
- `QuickKeys.Catalog(definitions,scripts)` 在项目及脚本模块之后追加只由引擎声明的 `beQuickKeys` 模块。`pick` 和 `create` 默认开启。`grave` 和 `key0` 到 `key9` 使用[对象快捷键模板](../editor/docs/desktop-review.md#对象快捷键)。`QuickKeys.Parse(value)` 返回对象名及有序组件名，空名表示不可创建。
- `Source.CreateUi(scene,active,name,types) -> Batch` 以一次场景事务返回新分支及根 ID。`be.scene/1` 的 empty 节点可带 `ui` 字符串数组，首项为 RectTransform。`Source.UiTypes(raw)` 解码数组。`Scene.Item.ui` 和授权扩展上下文的 `ui` 依次保留这些类型。SceneUi.Layer 以场景 ID 关联 Canvas 控件。布局组 `group` 只传递变换、可见性和裁剪。`CanvasSystem.CanvasHitBelow(sys,px,py,previous) -> int64` 从上次命中的 Canvas 索引继续，末尾回到最上层，未命中返回 -1。

### Editor 构建流水线和 CDN 管理

- `CdnServer.Session.cloud` 由 `BuildPanel.New(engine,project) -> Panel` 创建。显式点击后使用 `ExtensionWorker.TrustedShell(root) -> string` 和固定的 `editor/tools/cdn-upload.ps1`。 `Panel.Start(action) -> bool`、`Poll() -> bool`、`Close()` 管理单个后台任务。 `Select(index:int32) -> bool` 清除已有预览。
- 编辑器 `Ctrl+K` 对应 `Find`，通过 [GlobalSearch.Catalog](../editor/src/GlobalSearch.wang) 搜索层级、受限项目文件清单、菜单和设置。前缀依次为 `h:`、`p:`、`m:`、`s:`。项目结果使用 `Browser.View.RevealFile(path) -> bool`，设置结果复用 `Settings.View.Navigate`。原命令面板保留 `Ctrl+Shift+K`。
- `Ctrl+Shift+B` 对应 `window:BuildConfig`。在高级流水线中切换 `BuildPanel.Panel.SwitchLane("first"|"hot")` 时保留编辑草稿，清空计划和执行凭据。窗口的 Plan 和 Build 向 `editor/tools/build-config.ps1` 传同一 `-BuildLane first|hot`。脚本先按允许范围筛选，再解析所选节点的依赖，预览摘要包含所选页。省略参数的命令行调用仍按保存的 scope 运行。
- 首包和热更的直接入口为 [BuildDesk](../editor/src/BuildDesk.wang)，通过 `editor/tools/build-desk.ps1` 的固定 Action 分派。显式保存 `Editor/build-config.json` 使用 `be.player-config/1`（target、group、development，可选 branch、commit、edits、variant），执行时 group 绑定到资源图中的完整包。热更保留 `be.release/1` 元数据、签名 BE4 feed 和可选 delta，本机 Restore 以更高版本重新签名。
- [发行变体](../editor/docs/desktop-review.md#源码与变体) 保存在 `Editor/build-variants.json`，格式 `be.build-variants/1`。SaveVariant 使用 variantRevision 检查并发修改。仅把选中行写入快照，构建副本覆盖名称、应用包标识及可选图标。内置 [BuildVariant](../src/core/BuildVariant.wang) 提供 Id、Brand、ApplicationId、AppId、Endpoint、Environment、Channel、Review、Market 字符串函数，模块路径为 `BuildVariant.wang`。审核类型 cn-license 和 government 仅用于正式构建。变体版本历史按标识和发行维度隔离。
- Worker 使用 `-ApplicationId ID` 可绑定原始工程身份，无需预置游戏仓库。认证后 /info 的 sync 为 `be.source/1`。POST /sync/need 接收至多 512 个逗号分隔的小写 SHA-256，POST /sync/put/<摘要> 接收最多 32768 字节的小写十六进制内容。ConfigJob 的 snapshot 为清单索引摘要，重新排队时保持原值。/versions/<scope> 返回对应变体的资源历史。每个任务重建独立工程目录，校验内容、路径和基础身份后才应用变体。日志与 `be.build-source/1` 保留来源。
- 桌面发行物只携带 Worker 客户端，本机构建不读取远程注册表。源码版 `tools/config-worker.ps1 -Project PROJECT -PrepareOnly` 在目标机返回 `be.worker-preparation/1`，无需令牌，不启动服务。显式运行 `tools/config-worker.ps1 -Project PROJECT` 只监听回环，使用独立状态目录和专用令牌。Wang `ConfigJob(raw,app)` 只允许 first、hot 两类参数，禁止请求者指定工程路径、脚本或运行程序。启用此模式才提供 /versions、/queue/pause、/queue/resume、/jobs/<id>/cancel 与 /retry。下载校验 Worker 报告的 SHA-256。参见 [配置与限制](../editor/docs/desktop-review.md#注册和管理构建-worker)。
- `BuildConfig.From(row:json) -> Config` 和 `Config.Encode() -> json` 将 DataAsset 文档和有序节点存为 `Editor/BuildConfigs/<id>.json`，格式为 `be.build-config/1`。主工作区内置窗口 `BuildConfig` 使用 `BuildPanel.Pipelines(engine,project) -> Panel` 持有自己的任务，通过 `editor/tools/build-config.ps1` 运行选中资产。`scope=first|hot|all` 选择两条链路。节点为 `{kind,value}`，自定义节点输入 `be.build-node/1`。只允许热更链路使用投递节点。
- `Editor/cdn.json` 使用 `be.cdn/1`。 `List` 和 `Plan` 只读，`Upload` 要求相同站点和预览摘要。适配器接收 `-Request` 指向的 `be.cdn-upload/1` JSON，按 assets、catalog、release、refresh、preheat 顺序处理存在的阶段。参见 [Editor 上传说明](../editor/README.md#热更-ab-上传)。
- `tools/mini-game.ps1 -Delivery profile` 按原配置打首包，不同步或启动本地服务器。 `-Delivery local|remote -DeliveryUrl URL` 仅装配远端 AB 和清单，复用 `minigame/package.mjs` 的 `assemble(stage,dir,{assetsOnly:true})`。省略 Delivery 时保留原行为。

### 资产导入与平台纹理

- Project 面板通过 `Browser.View.RequestImport(row,visible)` 和 `LibraryIndex.Session.Advance(view,now)` 分批登记文件。 `ImportQueue.Queue.Start(index)/Claim()/Finish(index,ticket,error)` 允许并行任务，重置后旧票据失效。 `Texdecode.ThumbnailWorker(path,reply)` 只做 CPU 解码，`UploadThumbnail(raw:bytes)` 由图形线程执行。 `Browser.View.Shutdown()` 在编辑器退出时回收任务。
- `be.asset/1` 可带 [按平台保存的 texture 字段](asset-guid.md)。`be asset texture PROJECT ASSET PLATFORM CODEC` 显式设置，`be asset cook PROJECT PLATFORM [GROUP]` 返回 `be.asset-cook/1`。 `tools/cook-graph.ps1 -Platform` 选择本次首包资源，`cook-texture.ps1 -Platform -CacheOnly -PassThru` 返回缓存路径和处理统计。切目标不写侧车。
- `TexturePack.PlayerBlocks(src,w,h,format) -> Packed` 输入 RGBA8，输出单层单级 4×4 块。 `TextureAstc.NewPlayerEncoder().Block(px)` 复用编码表。首包 `BTA4` 和 `BTB7` 依次为 Android/iOS ASTC LDR 与 Windows BC7。头为 4 字节标记、小端 u16 宽高、u32 层数，每层字节数为 `ceil(w/4) × ceil(h/4) × 16`。 `update-player.ps1 -EmbeddedPlatform` 仅用于本地首包校验，签名纹理更新仍限定 BTX1/BTX2。

### 项目打包平台与 code

- `tools/be.ps1 target List|Plan|ExportConfig|Build|Install|Add|Remove` 调用 `tools/build-target.ps1`。项目在 `Editor/BuildTargets/<id>/` 声明 `be.build-target/1` 和 `Build.wang`。项目根目录为工作目录，入口接收一个相对路径 `build/targets/<id>/BuildConfig.json`。字段类型见 [构建目标协议](build-targets.md) 和 `src/tools/TargetBuildConfig.wang` 的 `Decode(text) -> BuildConfig`。仅 Build 会执行代码，Build、Install、Add 和 Remove 要求单独授权。平台扩展不参与编辑器回调的自动重载。
- `ScriptIde.RootDocument` 与 `WebDocument` 共同限定 code 与 Project 接受的文档。打开 Markdown、HTML、CSS、JavaScript 和 TypeScript 时仅解析源文本。平台清单可在 code 修改，手动刷新平台列表后读取。

### Windows 创作 SDK

- Windows Full 不内置静态 SDK。下载中心按需从 Wang 官方镜像获取 Windows Embed DLL、导入库和头文件。编译器和 SDK 版本由 editor/wang-release.json 统一约束。

### Project 排序与 Component 显示

- `Browser.View.order` 保存 `ProjectOrder.Index`。目录枚举只追加资源元数据。界面行号通过 `search.index` 映射到 `entries`，`search.active` 始终是当前快照的资源索引，`search.selected` 是显示行号。目录内文件夹在前，按名称自然排序。扁平搜索优先显示目录，同组保留匹配顺序。
- `View.EditorFilesCreated()` 在显式创建扩展或更新 SDK 后刷新 Project。单栏无搜索条件时展开 Editor。打开项目仍不运行扩展代码。
- `Chrome.ComponentBand` 统一绘制内置组件和注解面板的标题及分隔线。组件菜单的 `ComponentReference` 打开 code 中的 `Component` 接口帮助。`MonoBehaviour` 只作为文档搜索词。

### 编辑器显示密度

- `editor/src/Density.wang` 的 `ListRow()` 为层级、资源列表和控制台提供 20 像素行距，`TreeTop()` 统一层级起点。绘制、命中、拖拽分组和插入线共用行高。保留原生字号，裁掉字形纹理上下各 2 像素的空白。
- `PropertyRow()` 为 26 像素。项目设置分页共用 `OptionRows()`、`RailModules()`、`SearchRows()`、`IconRows()`，分别为 9、5、10、10。图标资源缩略图仍独立分页。暗色工作区和设置面板继续接受项目 `Editor/theme.css` 与 `Editor/admin.css` 的既有选择器。

### 注解方法与玩家边界

- 项目 `Editor/Extensions.wang` 直接导入唯一的 `@Editor.Host`，可信请求固定使用 `wang run --editor-entry`。Wang 直接在内存中生成经检查的静态调用。无宿主或存在手写 main 时拒绝执行。 `BEEXT1` 新增 hooks 和表单 button，`BEACTION1` 支持 predicate 与 patch。反馈带对象、草稿和源码版本约束。方法修改通过 `InspectorValues.Store.ApplyScript` 或 `ProjectPreferences.Space.ApplyScript` 整批校验，界面通过 `SettingsCatalog.Catalog.SetPredicate` 及 `ClearPredicates` 查询、失效条件结果。
- 玩家只使用 `--strip-editor` 投影后的源码与缓存，禁止引入 Editor 目录。 `@Editor.*` 元数据、`@Editor.Only` 声明和编辑器专有函数在前端裁剪。共享字段仍按游戏数据布局保留。仓库开发工具与项目编辑器扩展继续读取完整元数据。编译器必须同时支持互斥的 `--editor-entry` 与 `--strip-editor`。

### 注解绘制与字段迁移

- Wang Release 的 `nameof` 返回声明短名，`typeof` 返回静态类型字符串。[EditorApi.wang](../editor/examples/hot-extensions/EditorApi.wang) 的 `@Editor.Host Begin() -> Request` 提供 `Declare/Method/Trigger` 注册及派发、`Read/Change/Finish` 数据绑定、`Predicate` 条件反馈。项目入口只写 `@Editor.*` 声明。`PanelStorage.CreateExtensions/InstallSdk` 只写固定目的文件，保留定制 SDK。
- `BEEXT1` 增加 `object` 声明，`ExtensionProtocol.Contributions.objects` 保存解析好的对象目录，回调上下文增加 `properties`、`suffix` 与 `priority`。 `BESETTINGS1` 支持 float 和字段后的 meta 行。各列依次为 meta、字段 ID、逗号分隔的标志、分组、提示、显示条件、启用条件、旧字段名、步进。缺省元数据填 `-`。 `SettingsCatalog.Module.Visible/Enabled/Index`、`Option.Numeric/Number/Format/Nudge/Sample/Offset/Range`、`Values.Has/Store/Reset/Migrate/NeedsMigration` 供两种表单共用。
- `InspectorValues.Store.Select/Change/Undo/Refresh` 按场景路径与源 ID 管理单选值。 `PanelStorage.ObjectValues` 使用原文比较与原子写入，文件 `Editor/inspector-values.json` 的格式为 `be.editor-inspector/1`。每个记录与项目设置均使用 `be.editor-settings/1`。除原有 `values` 外，可选 `types` 与 `retained` 区别同形类型并保留历史类型。 `AnnotatedInspector.Panel` 管理布局、折叠、过滤和交互，`ProjectPreferences.Space.Start/Sample` 管理设置滑杆草稿。
- `ExtensionWorker.Worker.Survey(root)` 与 `StartChecked(engine,root,action,path,payload,revision)` 在后台核验内容版本。 `ProjectExtensions.Session.Observe(revision,now)` 合并连续变化并拒绝过期响应。 `CodeSession.TakeScriptSave` 通知保存。 `CodeFiles.Locate` 与 `CodeSession.AtIssue` 只定位项目 Editor 脚本，不覆盖未保存修改。

### 项目 Wang 热重载

- `editor/src/ProjectExtensions.wang` 的 `Session.Enable(root,engine,now)` 只由项目扩展管理器的明确授权触发。 `Workspace.State.ExtensionTick(now,check)` 轮询源码与当前预览文件、调度回调并丢弃过期响应。 `Disable()` 撤销当前会话，`Close()` 收回任务。打开项目不运行脚本。
- `ExtensionWorker.Worker.Start(engine,root,action,path,payload) -> bool` 通过 `tools/editor-extension.ps1` 和 `Get-Wang` 执行固定入口 `Editor/Extensions.wang`。 `Busy()`、`Poll()`、`Close()` 管理单个工作进程的结果。参数依次为动作、目标和 JSON 上下文。 `register`、`inspect`、`preview`、`command` 输出分别为 `BEEXT1`、`BEFIELDS1`、`BEDRAW1`、`BEACTION1`。工程端 API 见 [EditorApi.wang](../editor/examples/hot-extensions/EditorApi.wang)。
- `ExtensionProtocol.Parse/Inspect/Reply` 分别校验注册、检查器字段和命令结果。 `Toolbar.Tools.CanScripts/SetScripts`、`InspectorRules.Merge`、`SettingsCatalog.Merge`、`ProjectPreferences.Space.CanScripts/SetScripts` 与 `InspectorPreview.Panel.SetScripts` 将声明合入各自的界面，保持静态文件不变。脚本热重载错误保留已生效的注册，错误版本不会触发新回调。 `PreviewCommands.Parse` 验证并保留绘图指令，`Pending/BeginJob/Complete/RefreshScript` 负责所选资源的请求。 `PanelStorage.CreateExtensions` 创建缺失的入口与两个 SDK 模板文件。`InstallHelpers` 仅补齐缺失的 SDK。
- `MaterialCatalog.Stamp(path)` 返回文件版本。 `ExtensionManager` 提供管理窗口、入口标志和动态检查器行。 `CodeHelp.Build` 包含项目 API 文档。

### Inspector 预览、播放栏与使用指引

- `PreviewRegistry.New() -> Registry`、`Registry.Register(suffix,priority,renderer) -> bool` 接受已编译进宿主的 Wang `Renderer`。生命周期为 `Load(path:string,data:bytes) -> bool`、`Draw(v,x,y,w,h,yaw,pitch,zoom)`、`Release()`。返回失败也释放资源。宿主在首次选择前通过 `state.preview.registry` 注册。项目声明 `Editor/previews.beui` 使用 `BEPREVIEW1`。 `InspectorPreview.Panel.Select(path)` 跟随项目选择，空路径回到场景。 `Scene.Turntable` 只使用独立视角与已校验的网格。
- `EditorGuide.Parse(text) -> Book` 解析 `Editor/editor-guide.beui` 的 `BEGUIDE1`。 `Session.Open(root,settings)` 进入选择页，`Locate(hits,width,height)` 每帧定位。 `Input(key,id,wheel,width,height) -> bool` 返回是否消费输入。引导期间只允许当前步指定的导航点击通过。
- `Toolbar.Before(t,zh,start)` 和 `Toolbar.After(t,v,zh,pos)` 分配 `play-before` 与 `play-after`。 `PlayRate.Parse(text)`、`Format(rate)` 与 `Clock.Scale(elapsed,rate)` 使用百分之一倍整数。Windows 已握手的本地嵌入玩家使用 `WM_APP+31` 命令 18，`lParam=0..200`，100 为原速。联机、越界或失去父窗口的命令返回 0。原有暂停和单步仍单独处理。
- `CodeFiles` 支持已有的 `Editor/{settings,previews,editor-guide,toolbar}.beui`，保存前校验对应格式。 `Workspace.State.AdvancePreview(now,show)` 使用编辑器时间，仅驱动模型展示。 `WindowSurface.Sheet` 与 `Motion` 的 GPU 缓存归主窗口所有，普通重绘优先于预览的局部重绘。

### 编辑器项目设置

- `SettingsCatalog.Parse(text)` 处理 `Editor/settings.beui` 的 `BESETTINGS1` 模块声明。`SettingsCatalog.Decode(text)` 读取 `Editor/project-settings.json` 的 `be.editor-settings/1` 覆盖值。字段键为 `module.field`，图标键为 `icon.slot`。示例和约束见[项目设置](../editor/docs/desktop-review.md#项目图标与扩展模块)。
- `PanelStorage.ReadOptions(root,definitions)` 只允许这两个固定路径。`SaveOptions(root,expected,text)` 比较原文后写入覆盖值，`CreateOptions(root)` 仅创建不存在的示例声明。POSIX 的 `Host.PublishStaged(temp,path,replace)` 区分首次创建和替换。读取或搜索不运行项目脚本。

### Inspector 变换

- `be.scene/1` 的可选局部旋转字段 `pitch`、`yaw`、`roll` 分别对应 X、Y、Z 弧度，缺省为零。编辑器和构建共用 `Rz · Ry · Rx` 约定。子节点使用 X 或 Z 旋转时，父级世界缩放须均匀。Inspector 数值显示和输入为度。
- `Source.UniformScale(scene,ids,value)` 原子修改选中节点的局部缩放。`Workspace.State.scaleLocked` 是会话开关。`ScrubSample(v,focusedCapture,down,fine,fast)` 接收拖动采样，松开时提交。场景与 Game 的绘制、选取和 `SurfacePreview.Bind` 使用 `Rotation.Basis` 表达旋转。

### 编辑器视频录制

- `Recording.Session.Begin(mode) -> bool` 只接受 `Editor`、`Scene` 和 `Game`。`Mark(target,x,y,w,h)` 使用左上角客户区坐标，`Capture(v,root,nativePlayer,zh,now)` 在交换缓冲之前取样，`Stop(now,zh,reason)` 结束 MP4。时间参数为编辑器毫秒，不影响模拟。
- `Journal.RecordingScope(project) -> WriteSet` 仅在显式开始录制时创建用户视频目录。主窗口用 `Toolbar.RecordingOptions(t,group,zh,active,saved)` 提供录制范围、停止和文件定位命令。录制独立于游戏任务和回放。

### 编辑器 code 窗口

- `Layouts.PanelKey(54,false,false)` 返回 `window:Code`。独立窗口管理器为 `Code` 保留一个 `CodeSession.Session`，不参与停靠。`EditorWindows.ShouldPoll(m:Manager,v:gui.Ui) -> bool` 在 macOS 按事件所属窗口分配输入。
- `CodeSession.Session.Start(root,path,zh)` 打开脚本，`RequestClose() -> bool` 检查全部标签。`CodeBuffer.Buffer.Select(anchor,caret)` 使用从零开始的 Unicode 码点偏移，`Go(line)` 使用从一开始的行号。`CodeHelp.Build(zh)` 提供离线帮助。
- `CodeFiles.Read(root,path) -> Source` 将空脚本与读取失败分开。`CodeFiles.Save(root,buffer,trusted) -> string` 先核验工程根、权限和原文。`Host.PhysicalPath(path,kind) -> bool` 提供 POSIX 逐级目录检查。`Host.BoundedSnapshot` 在 Windows 也允许显式设置最小长度为零。

### 编辑器日志

- `Journal.GameStarted(projectRoot:string,event:string) -> bool` 只接受 `play`、`live` 和 `duo`。普通 `Record` 不触发新局换卷。`Console.Buffer.BeginRun()` 标记构建起点，`CommitRun() -> bool` 只提交一次，`CancelRun()` 保留已有内容。
- `be editor log [--tail N] [--skip N] [--archive 1..7]` 返回 `file`、`lines`、`hasOlder`。默认仅取当前卷最后 20 行。

### 0.4.4 · 媒体和帧开销

- `Gif.Decode(raw:bytes,budget:int32) -> Clip` 返回合成后的 RGBA 帧和毫秒时间表。`Clip.FrameAt(ms:int64) -> int32` 由调用者提供时间。`RasterDecode.Decode(raw:bytes,kind:string,budget:int32)` 按像素预算解码静态图片。
- `Cursor.FromPng(raw:bytes,x:int64,y:int64) -> Cursor` 配合 `Apply`、`Restore`、`Close`。`Video.OpenUrl` 和 `Video.PlayerUrl` 单独接受网络源，原本地接口保留。macOS 使用 `ApplePlayer.Open(parent,path,remote,w,h)`。
- Web 项目可选 `media.settings.json` 的 `be.media/1`。发布目录只复制声明的媒体资源。Web 与小游戏输出同一逻辑帧的姿态和精灵批次，设计分辨率由构建参数传入。


- `be.agent/1` 的 `inspect`、`preview`、`patch` 增加 `studio`。`StudioAssets.Catalog() -> string` 返回 `be.studio/1`。预览用 `--recipe JSON`，保存还需要 `--expect` 与 `--expect-next`，新建时使用 `missing`。见[项目绘制](agent-cli.md#在项目内绘制图标和地图)。
- `ProjectStudio.Grid.Apply(ops:json) -> bool` 和 `Export(path:string) -> bytes` 处理像素与地图数据。编辑器的 `StudioPanel.Panel.Recipe() -> json` 导出同一格式。项目内的图标、图集、地图、地形、音效与特效由编辑器写入，玩家无需加载 Studio。

### 0.4.2 · 玩法帧与安装版 Agent

- [新建项目](frame-api.md)的 `FrameApiVersion() -> int64` 返回 2。`frame(session: Session, ticks: int64, keys: int64)` 更新 3D 的 `poses` 或 2D 的 `info`，`sprites(session: Session, width: int64, height: int64)` 更新 `batch`。三者均由当前 Session 持有。`Duo.frame` 同样原位更新。无接口版本声明的项目继续使用已有的生成约定。
- v2 的 `project_frame_api() -> int64`、`project_frame(session,ticks,keys)`、`project_frame_value(session,index:int32) -> float64` 供 Wang Player 调用。`project_sprites(session,width,height) -> int32` 返回浮点数的个数，`project_sprite_value(session,index:int32) -> float64` 按索引读取。`project_duo` 直接推进同一实例。
- 新版飘字用 `damage-batch/2` 标记。`Pool.Measure(index,used,ox,oy,w,h) -> int32` 与绑定层 `Measure(binding,index,used,ox,oy,w,h) -> int32` 更新池内的字形数据，`Session.DrawNumbers` 按顺序调用 `Emit`。旧绑定保持原输出。
- `be.agent/1` 增加 `expectNext`。`patch game` 和 `patch scene` 可同时传入 `--expect` 与 `--expect-next`，后者比较预览结果摘要，冲突退出码 3。`AgentCli.CliRun` 在 `call`、`batch` 的 JSON 无效时返回含 `ok:false` 的对象。
- 安装版 `InstalledStartup.ProjectRoot` 默认返回用户目录下的 `BlackEngine/Projects/Untitled`。`be demo list` 仅查询，`be demo fetch NAME [http|git] [ORIGIN]` 按清单下载和校验，`be demo clone HTTPS_URL NEW_DIRECTORY` 克隆独立仓库。安装包不含示例游戏。
- `Get-BeAppFile` 的应用名增加 `gltf-inspect`、`package-inspect` 和 `module-pack`。安装版 `package` 使用 `portable-plan` 与 `portable-verify` 读取项目的 Git 依赖。`InstalledStartup.Files()` 的启动清单新增 `AGENTS.md`，只在创建项目时复制。

### 0.4.1 · 场景批量编辑

- `Source.SceneEdits(s:string,ids:List<string>,keys:List<string>,values:List<string>)->string` 按三份等长列表处理至多 384 个字段。每个 `(id,key)` 只允许一次。使用原来的编辑值格式。无法生成完整合法候选时返回空串。
- `AgentEdit.PlanBatch(document:string,edits:string)->Batch` 把场景 JSON 数组转换为上述字段，返回 `text`、`error` 和请求顺序。`Batch.Report(path:string,before:string,preview:bool)->string` 只汇报所选节点的差异。失败时两者都不返回部分结果。
- `be.agent/1` 增加 `batch`，允许单场景使用 `--edits` 替代 `--node` 与单项字段。批量响应保留原 `revision` 并用 `nextRevision` 表示结果。单节点与设置检查会核对显式传入的 `--expect`。退出码和冲突处理见[Agent 文档](agent-cli.md#一次修改多个场景节点)。

### 0.4.0 · 发布、编辑和所有权

- `Get-Wang [-WangExe <路径>]` 选择 Release 编译器。`Invoke-BeProcess -EditorShell` 保留 `BlackEngine.EditorExit`，外层脚本用 2 表示参数或数据被拒，3 表示版本冲突。分发和开发入口见[桌面包](desktop-distribution.md)。
- [工程编辑](agent-cli.md)的发现格式为 `be.agent/1`。`AgentEdit.Capabilities()`、`Query(path,scene,keyword,limit,offset)` 和 `Plan(target,document,id,fields,devices)` 由无窗口编辑器调用。页码跨完整文档版本时拒绝继续。`be agent batch` 在一次调用内共享临时场景，`editor.prefab.compose` 产生一条可撤销历史。
- `EditorWindows.Attach(m:Manager,v:Rc<gui.Ui>)`、`CanvasInspector.SpanBuffer.Encode(img,stride,radius)`、`GameToolbar.Gesture(s,v)` 与 `Pan(s,v,stop)` 显式传递 UI 或复用缓冲。`Desktop.HdCapture(platform,smoke)` 决定验收截图规格。`Host.ExecutablePath()`、`PlainDirectory(path)`、`EnterStarterProject(root)`、`CreateStarter(profile,files,contents,marker)` 与 `InstalledStartup.WindowsAliasRoot(executable,distribution,runtime)` 用于随包启动。`Host.LStatKind`、`LStatVersion` 在 Linux 使用 `DecodeLinuxStatx`。
- `DesktopGL.Available(library,name)`、`DesktopRuntime.SessionError(connected,glx)` 与 `Report.Diagnostic()` 区分库、符号和显示会话不可用。`Image.StoreChannel(i,value)`、`Vec3.NormalizeInto(x,y,z)`、`Vec4.OrthoPoint(width,height,scale)` 和粒子池 `SetMotion(i,px,py,pz,vx,vy,vz)` 写回接收者。
- PNG 低层接口变更。`PngDecode.Decode(input:bytes,maxPixels:int32) -> Image` 返回紧密排列的 RGBA8 `bytes`。原先使用三参数、`PngDecResult` 或 `List<int64>` 的源码须迁移。需要文件上限、输出字节及工作量预算时，调用 `ImageIo.LoadPng(path,max_bytes,max_output_bytes,max_work)`。调色板解码使用 `PngPalette.Decode(input,maxOutput,maxWork)`。
- 场景中用 `Scene.RemoveAt(index)` 同步删除实体和持有引用，`Entity.SetMesh(mesh)` 同步更新网格及其持有引用。Prefab 和实例共享网格，变换按实例复制。`ManagerEvent` 返回值快照。`RegGet` 和 `RegAt` 返回可操作的组件。`ComponentRegistry.items` 改用 `ComponentList`，保留 `Len/Get/Set/Push/Remove/Clear`。`BrainGet` 和 `StateDrivenActive` 保持实时相机身份，`Shot.Snapshot()` 与时间线取样复制向量。
- 推荐使用原有工厂创建相机、组件、Prefab、编辑器、撤销历史和布局。直接构造内部记录的代码需同步持有字段。`EditorState` 新增 `font_owner` 和 `gi_binding`，`History` 与 `PanelLayout` 新增 `owner`。`EditorExecutor`、`EditorResourceReader`、`HostState` 和 `NativeSlot` 使用 `binding`。`EditorState.SelectChanged(id)` 更新选择和脏标志，撤销记录仍由上层事务创建。
- `OptionalPackages.PlayerCompanion(root:string)` 解析可选库随附的玩家入口。`WbcModules.Report.declarations` 单独计接口声明。历史诊断包的 `Reader.Fail(msg)` 报告解码错误，`MethodCode`、`CodeUnit`、`StackMap`、`WangImage` 和 `Lib2Image` 提供独立 `Snapshot()`。装载旧诊断镜像时复制一次。线上格式仍受 `WANGWBC1` 准入约束。

### 2026-12-22 · 角色图像和 GPU 暂存生命周期

- `Gzip.NewBuffer() -> Buffer` 持有可增长的独立输出存储。`DecodeZlibBuffered(data,offset,length,size,tailSize,pad,work) -> SplitResult` 仅提交 `data[pad..pad+size-tailSize)` 和 `tail`。输入必须独立，下一次使用同一 work 前消费完结果。历史距离与 Adler-32 只覆盖当前流。`DecodeZlibSplit` 仍返回独立、等长的前部和尾部。
- `PngDecode.NewDecoder() -> Decoder` 的 `Decode(input,maxPixels) -> Image` 借用缓冲的前 `width*height*4` 个字节，下一次调用后失效。独立 `PngDecode.Decode` 和 `SkinTextures.DecodeBudget` 继续提供精确大小、互不覆盖的像素。
- `SkinTextures.Open(asset,pixels) -> Cursor` 的 `Read(asset)` 按槽位消费，`Done()` 仅在完整成功时成立。`Inspect(asset,pixels) -> Cursor` 在无窗口路径实际解码全部图片。`SkinUpload.TryPrepareStream(asset,limit,pixels) -> Prepared` 只备好网格和姿势，`streamPixels>0` 且 `decoded.ok=false`。调用方还需 `Inspect` 或 `SkinnedMeshRenderer.TryCreate`。`Prepared.ReleaseStaging()` 一次性分离网格和已持有的 CPU 图像，流式模式返回 0 字节。
- `SkinTexturesGL.NewSource(asset,decoded,streamPixels) -> TextureSet` 在 0 时沿用独立图像，否则逐槽解码上传。失败回收整组句柄，恢复 GL unpack 状态。`TextureSet` 的 `decodedPixels`、`largestDecodedImageBytes`、`decodeAllocations`、`decodeAllocatedBytes` 与 mesh/texture 的 `uploadAllocations`、`uploadPeakBytes`、`uploadBytes`、`uploadCalls` 分开计数。`Renderer.SetMapParameters(slot,y,z,w)` 在有效槽位写材质参数。`PreviewGL.NewFilter` 管理一张可重用的颜色目标。见 [复验](model-memory.md)。

### 2026-12-22 · MMD、模块裁切与可选包

- [MMD 数据包](../packages/wang-mmd/README.md) 的 `Mmd.Read(data:bytes) -> Model`、`LegacyName.Decode(label:string) -> string`、`Vmd.Read(data:bytes) -> Motion` 和 `Vmd.NewPose() -> Pose` 不访问工程目录。骨 ID、UV 和外部纹理名保留原始语义。`MmdSpace.Z` 和 `Corner` 负责转为引擎坐标及绕序。
- [运行时](mmd-models.md) 的 `MmdSkin.Preview(data)`、`MotionPreview(data)`、`Import(data:bytes,images:List<bytes>,allowLinear:bool) -> Result` 分别生成静态预览、运动预览及显式 PNG 绑定。`images` 按源槽号排列。`MmdMotion.Bind(model,data)` 与 `BindMapped(model,data,aliases:Map<string,string>) -> Binding` 一次性建立映射，`Binding.Sample(asset,pose,seconds,weight) -> bool` 复用姿势。`SkinPose.Pose.SetLocalTR(asset,node,x,y,z,qx,qy,qz,qw) -> bool` 在 `Prepare` 与 `Commit` 之间写入局部平移和旋转。`MmdStatic.Encode(data:bytes) -> Result` 仅提交静态场景几何。
- 编辑器使用 `Browser.MmdPath(path)`、`MeshMmd.Decode(raw,path) -> Preview` 和 `MeshMmdMotion.Bind(raw,path,track) -> Player`。`MeshMotion.VmdClock(frames)`、`VmdTime(frame)` 和 `VmdFrame(ms)` 在 30 帧时间基准和毫秒间转换。`MeshData.Mesh.textureSlots` 按实际使用顺序保存源槽号，`Diffuse.texture` 指向紧凑的 `maps` 下标。`AttachMaps(inputs)` 要求完整图组，`UpdateMaps(inputs)` 的空字节表示沿用对应槽，返回非空错误时保留旧组。`DetachMaps()` 恢复材质色。
- `Models.Inspect(blob:host.Blob,index:int32) -> Selection` 返回 `total` 与 `batches`，替代写出参数。读批次内指针时必须保持源 Blob 存活。`Host.DirectoryCursor() -> PosixDirectory` 的调用方按 `Open(path)`、`Next()`、`Close()` 管理目录句柄。
- [模块选择](player-modules.md) 的 `Asmdef.Register` 和 `DefAt` 采用独立快照。`ModulePolicy.ReadProject(text,gameplay,platform,overrideLevel,windowsDuo) -> Selection` 负责工程入口，`Read` 省略 Duo。`ModuleStrip.Select(graph,level,platform,defines,entries,preserve,exclude) -> Plan` 计算保留集合。`BuildStripping.Defaults()` 返回的选择只属于当前工程，`Host.HasModulePolicy(project)` 与 `LaunchWithStrip(task,engine,project,action,graphics,level)` 不改配置文件。
- `WbcModules.Inspect(data:bytes) -> Report` 解析 `WANGWBC1`。`ModuleEvidence.Read(data:bytes,pack:string) -> Evidence` 与 `ModuleInventory.Inspect(selection,portableGraph) -> Audit` 分别读取产物和导入图。`Draft(selection,audit)` 生成初稿。`Manifest(selection,id,build:string,audit,evidence)` 将十进制构建号 1–9999 写作 JSON 整数。`Verify(evidence,text)`、`WebBinding(receipt,html,wasmSha256)`、`Compatible(base,installed,next,update)` 成功均返回空串。`PlayerResources.Read(data:bytes)` 仅读取 Windows PE 资源。预检不执行字节码或激活更新。
- [可选包](optional-packages.md) 的 `OptionalPackages.Inspect(action,project,names,home) -> json` 返回目录、依赖建议或核验结果。`PlayerPaths() -> Map<string,string>` 与 `PlayerLibraries(project,home) -> json` 约束可暂存的本地来源。`ui.Query(m)` 后通过 `m.markers.Get(m.visible.Get(i))` 读取标记。`ui.Surface(w,h,rgb)` 拷贝输入，调用方自有缓冲可用结构体初始化。`FontStoreFace` 与 `FontStoreResolve` 返回独立快照，帧内使用 `FontStoreDrawChar` 或 `FontStoreDrawText`。`Deflate.Adler32(data:List<int64>) -> int64` 与 `Inflate.ZlibDecompress` 共用校验口径。

### Ownership migration for input and interpolation

- [Actions](input-actions.md) exposes `RouterPush(r: ActionRouter, name: string) -> int32`. The router constructs the map. Read the live map through `r.maps.Get(slot)`. `MapBind(m: ActionMap, action: string, b: Binding) -> int32` copies a binding. `MapSetBindingScale(m: ActionMap, action: string, slot: int32, scale: float64) -> bool` updates that copy.
- `MapSetAxis` 将非有限值置为零。非有限倍率或死区的配置操作保留动作表。`MapBind` 和 `MapSetBindingScale` 分别返回 `-1` 与 `false`。向量动作的边沿由过滤后的向量决定。
- [FixedTick](fixed-tick.md) keeps `InterpolatorNew(from: Snapshot, to: Snapshot, mode: int64) -> Interpolator` and takes independent snapshots. `InterpolatePair(from: Snapshot, to: Snapshot, mode: int64, alphaQ: int64) -> InterpolatedState` borrows current endpoints for a single sample.
- The Editor, macOS Player, examples and packages use the same locked [wang-gui](https://github.com/neko233-com/wang-gui/releases) revision. Use checked dock and cache indices, `tracks_append` and `replay(window,cache,id)`.

Status labels are mandatory on every capability claim:
`[implemented]` (runs on this machine, command in the report) · `[partial]` (runs with a named limit) ·
`[planned]` (designed, absent) · `[blocked]` (implemented up to a missing Wang/OS capability — always name it).

## [partial] HD 与分段离屏渲染

- `src/render/DisplayProfile.wang` 的 `Resolve(name:string,width:int64,height:int64,scalePercent:int64,portrait:bool,postOn:bool)->Profile` 返回 ok、error、name、width、height、scalePercent、postOn、pixels、bandRows、rgbaBytes、pngBytes、bufferBytes。`PositiveNumber(text:string)->int64` 解析 1 至 4 位正整数，失败返回 -1。
- `Pipeline.RenderBand(sc:scene.Scene,cam:scene.Camera,img:image.Image,stats:RenderStats,fullHeight:int64,offsetY:int64)->bool` 使用全幅透视，写入半开区间 `[offsetY,offsetY+img.h)`，无效区间或缓冲不足返回 false。原有整帧接口保持不变。
- `DisplayCapture.Save(sc:scene.Scene,cam:scene.Camera,profile:display.Profile,path:string)->string` 写 RGBA8 PNG 并返回统计。主程序 demo 默认 hd，自定义宽高仅用于 pixel。macOS 已验 HD 和 4K，整帧后处理上限 2,073,600 像素。见[命令和预算](display-profile.md)。

## 编辑器分隔条按比例吸附

- `editor/src/SplitSteps.wang` 的 `snap(first,total)`、`shifted(first,total,delta,enabled)` 和 `share(first,second)` 使用 int64 客户区像素，enabled 为 bool，返回 int64。share 对非正尺寸返回 -1。
- `docktree.resize_step(t:Tree,index:int32,dx:int64,dy:int64,snap:bool)->bool` 与 `layouts.preview_columns_step(p:Plan,b:Book,w:int64,h:int64,edge:string,dx:int64,snap:bool)->bool` 从捕获时的布局求解。现有 resize 和 preview_columns 保持自由拖动。两模块新增 leading_pixels 和 trailing_pixels，参数分别为 (Tree,int32) 或 (Plan,string)，不可用时返回 0。
- `workspace.divider_share(s:State,v:gui.Ui,edge:string)->int64` 返回实际首侧百分比，分隔条不可用时返回 -1。布局回放保持 blackengine.layout-replay/1，在拖动截图行增加可选 previewShare，见[操作和回读](../editor/docs/layout-replay.md#吸附回放)。

## 对象池跨帧回收

`src/core/ObjectPool.wang` 保留原槽号接口。下列签名中 p 为 ObjectPool，id 和 serial 为 int64。

- `ObjectSerial(p,id) -> int64` 对活动槽返回池内唯一的正序号，对无效槽返回 0。`used` 数组保存最后发放序号，0 代表从未发放。旧代码检查使用历史时应判断大于 0。
- `ObjectIsCurrent(p,id,serial) -> bool` 无副作用。`ObjectReleaseCurrent(p,id,serial) -> bool` 对越界返回范围错误，对已释放或序号不匹配返回 `PoolErrStaleCode()`，保留当前载荷和分配状态。序号只在同一池实例中有效。
- `ObjectPeakUsed(p)`、`ObjectFullCount(p)`、`ObjectStaleCount(p)` 均返回 int64。发放序号达 int64 上限后 `ObjectPeek` 和 `ObjectAcquire` 返回 -1，尚有空位时申请错误码为 `PoolErrExhaustedCode()`。验证见[对象池](frame-anim-pool.md#跨帧回调和复用安全)。

## 1. Measured facts (2026-12-10, this machine)

| Fact | Number | Consequence |
|---|---|---|
| Native AOT loop (`build-bin --backend native`) | ~300 M simple ops/s | simulation + rasterizer in Wang is viable |
| Interpreter (`wang run`) | ~0.33 M ops/s | ~900× slower, tests must stay tiny |
| `image.clear` 640×360 | 5 ms | full-clear every frame is fine |
| `image.plot` 230 400 px | 5 ms (~46 M px/s) | 640×360 stills, 320×180 for animation |
| PPM dump 640×360 | 394 ms | large text dumps are slow; PNG hex needs `List.join` in AOT |

AOT gaps found while building this kernel (owned by the `wang` lane, not by engine lanes):
`Math.Sqrt/sin/cos/...`, `List.join`, and quadratic string `+` on multi-KB strings.

## 2. Language gotchas — every lane hits these

- Use `const` for fixed bindings and `var` for reassignment, including at module scope.
- No bitwise `^ & | << >>`. Masks go through `png.xor32` / arithmetic (`%`, `/\`, `*`, `/`).
- No `match`, no `enum`, no `trait`, no `null`. `if` / `else if` only.
- `(expr) as T` is rejected. Bind to a local, then cast: `const n = x + y; const i = n as int32;`
- List index is `int32`: `list.Get(i as int32)`; builder is `List.New()`; append is `push`.
- List has no `add`; string has no `byte_at`.
- Methods take no receiver parameter; `self` is implicit (`pub fn area() -> float64 { return self.w; }`).
- `@Version("1")` must come **after** all `import` lines.
- String literals have no `\"` escape inside interpolation — bind first.
- `import "relative/path.wang" as alias;` resolves **relative to the importing file**, so a file in
  `src/core/` imports its sibling as `import "Png.wang" as png;`.
- Integer division truncates toward zero; keep depth/hash math non-negative.

## 3. Module map & ownership (one writer per file)

```
src/core/Png.wang        [LOCKED][done by integrator]  PNG encoder, xor32, write_png, encode
src/core/Image.wang      [LOCKED][done by integrator]  Image, pack_rgb, plot, blend, fill_rect, save_png, save_ppm, frame_hash
src/core/Bmath.wang      lane CORE     Vec2/Vec3/Vec4/Quat/Mat4 + scalar helpers
src/core/Scene.wang      lane CORE     Transform/Entity/Mesh/Material/Light/Camera/Scene
src/render/Raster.wang   lane RENDER   triangle raster, z-buffer, backface cull, line/quad helpers
src/render/Shade.wang    lane RENDER   directional + ambient + specular shading
src/render/Shadow.wang   lane RENDER   light-space depth pass + shadow lookup
src/render/Pipeline.wang lane RENDER   render_scene(scene, camera, image) -> RenderStats
src/render/Backend.wang  lane RENDER   backend registry: soft | vulkan | metal | webgpu（d3d12 已移除）
src/ui/Text.wang         lane UI       built-in 5x7 bitmap font, glyph coverage ASCII 32..126
src/ui/Atlas.wang        lane UI       atlas packing + uv rects + glyph lookup
src/ui/Batch.wang        lane UI       dirty-flag batch builder, draw-call merge, stats
src/ui/Event.wang        lane UI       hit testing, pointer dispatch, hover/press/click
src/ui/Canvas.wang       lane UI       Canvas + RectTransform anchors + layout groups
src/ui/Widgets.wang      lane UI       Image/Text/Button/Panel widgets over batch+canvas
src/editor/Editor.wang   lane EDITOR   editor shell loop, panels, selection, gizm-s free camera
src/editor/SceneIo.wang lane EDITOR   scene save/load through `import json;`
src/game/Mario.wang      lane GAME     3D platformer: physics, level, camera follow, goals
src/main.wang            integrator    entry: modes `demo|editor|game|bench`
tools/be.wang            lane TOOLING  CLI: run/render/pack/test/status
scripts/*.ps1            lane TOOLING  build/test/render/pack, no CI
```

A lane may **read** any file, may **write** only its own files, and must not create files outside its list.
If a lane needs a new shared symbol, it writes to `docs/lane-notes/<lane>.md` and integrates locally instead.

## 4. Frozen API

### 4.1 `core/Bmath.wang`

```wang
pub class Vec2 { x: float64; y: float64; }
pub class Vec3 { x: float64; y: float64; z: float64; }
pub class Vec4 { x: float64; y: float64; z: float64; w: float64; }
pub class Quat { x: float64; y: float64; z: float64; w: float64; }
pub class Mat4 { m: List<float64>; }        // column-major, 16 entries
pub class Rect { x: float64; y: float64; w: float64; h: float64; }

pub fn v2(x: float64, y: float64) -> Vec2
pub fn v3(x: float64, y: float64, z: float64) -> Vec3
pub fn v4(x: float64, y: float64, z: float64, w: float64) -> Vec4
pub fn v3_add(a: Vec3, b: Vec3) -> Vec3
pub fn v3_sub(a: Vec3, b: Vec3) -> Vec3
pub fn v3_scale(a: Vec3, k: float64) -> Vec3
pub fn v3_mul(a: Vec3, b: Vec3) -> Vec3
pub fn v3_dot(a: Vec3, b: Vec3) -> float64
pub fn v3_cross(a: Vec3, b: Vec3) -> Vec3
pub fn v3_len(a: Vec3) -> float64
pub fn v3_norm(a: Vec3) -> Vec3
pub fn v3_lerp(a: Vec3, b: Vec3, t: float64) -> Vec3
pub fn clampf(v: float64, lo: float64, hi: float64) -> float64
pub fn lerpf(a: float64, b: float64, t: float64) -> float64
pub fn rad(deg: float64) -> float64

pub fn mat4_identity() -> Mat4
pub fn mat4_mul(a: Mat4, b: Mat4) -> Mat4
pub fn mat4_translate(t: Vec3) -> Mat4
pub fn mat4_scale(s: Vec3) -> Mat4
pub fn mat4_rotate_x(a: float64) -> Mat4
pub fn mat4_rotate_y(a: float64) -> Mat4
pub fn mat4_rotate_z(a: float64) -> Mat4
pub fn mat4_perspective(fov_rad: float64, aspect: float64, near: float64, far: float64) -> Mat4
pub fn mat4_ortho(l: float64, r: float64, b: float64, t: float64, n: float64, f: float64) -> Mat4
pub fn mat4_look_at(eye: Vec3, target: Vec3, up: Vec3) -> Mat4
pub fn mat4_trs(pos: Vec3, rot_euler: Vec3, scale: Vec3) -> Mat4
pub fn mat4_point(m: Mat4, p: Vec3) -> Vec4      // transform, w kept for perspective divide
pub fn mat4_dir(m: Mat4, p: Vec3) -> Vec3

// Quat — (x, y, z, w), right-handed, column vectors; QuatMul(a, b) = a · b,
// so b rotates the vector first, then a. Code uses PascalCase naming.
pub fn QuatIdentity() -> Quat
pub fn QuatFromAxisAngle(axis: Vec3, angle_rad: float64) -> Quat   // axis normalized; zero axis -> identity
pub fn QuatFromEuler(e: Vec3) -> Quat                              // Z-Y-X, q = qz · qy · qx, radians; matches Mat4Trs
pub fn QuatMul(a: Quat, b: Quat) -> Quat
pub fn QuatConj(q: Quat) -> Quat
pub fn QuatLen(q: Quat) -> float64
pub fn QuatDot(a: Quat, b: Quat) -> float64
pub fn QuatNorm(q: Quat) -> Quat                                   // near-zero (len² < 1e-12) -> identity, no NaN
pub fn QuatInverse(q: Quat) -> Quat                                // near-zero -> identity (same safety rule as QuatNorm)
pub fn QuatRotateVec(q: Quat, v: Vec3) -> Vec3                     // expects a normalized quaternion
pub fn QuatToMat4(q: Quat) -> Mat4                                 // rotation-only, column-major
pub fn Mat4ToQuat(m: Mat4) -> Quat                                 // rotation part only; translation/scale ignored
pub fn QuatSlerp(a: Quat, b: Quat, t: float64) -> Quat             // shortest arc; t clamped to [0, 1]; near-parallel -> nlerp
```

`Mat4.m` is column-major so `mat4_mul(a, b)` matches `a * b` in the usual math sense.
`QuatFromEuler` uses the same Z-Y-X order as `mat4_trs`: `R = Rz · Ry · Rx` on column vectors.

### 4.2 `core/Scene.wang`

```wang
pub class Transform { position: Vec3; rotation: Vec3; scale: Vec3; }
pub class Mesh { positions: List<float64>; normals: List<float64>; uvs: List<float64>; indices: List<int64>; }
pub class Material { albedo: int64; emissive: int64; roughness: float64; alpha: int64; texture: Texture; }  // Texture from core/Texture.wang
pub class Light { dir: Vec3; color: int64; intensity: float64; casts_shadow: bool; }
pub class Camera { position: Vec3; target: Vec3; up: Vec3; fov_deg: float64; near: float64; far: float64; }
pub class Entity { id: int64; name: string; transform: Transform; mesh: Mesh; material: Material; visible: bool; detail_layer: int64; spin: bool; tint: bool; }
pub class Scene { entities: List<Entity>; light: Light; ambient: float64; }

pub fn transform_default() -> Transform
pub fn camera_default() -> Camera
pub fn light_default() -> Light
pub fn material_default() -> Material
pub fn mesh_cube() -> Mesh
pub fn mesh_plane(subdiv: int64) -> Mesh
pub fn mesh_pyramid() -> Mesh
pub fn entity_new(id: int64, name: string, mesh: Mesh, material: Material) -> Entity
pub fn scene_new() -> Scene
pub fn scene_add(scene: Scene, e: Entity)
pub fn mat_solid(color: int64) -> Material
```

### 4.3 `render/*.wang`

```wang
// Raster.wang
pub class Vertex { x: float64; y: float64; z: float64; inv_w: float64; nx: float64; ny: float64; nz: float64; u: float64; v: float64; shade: float64; wx: float64; wy: float64; wz: float64; lx: float64; ly: float64; lz: float64; }
pub class RasterStats { triangles: int64; drawn: int64; culled: int64; clipped: int64; pixels: int64; }
pub fn raster_stats_new() -> RasterStats
pub fn draw_triangle(img: Image, a: Vertex, b: Vertex, c: Vertex, flat: int64, stats: RasterStats) -> void
pub fn draw_triangle_shadow(img: Image, a: Vertex, b: Vertex, c: Vertex, flat: int64, stats: RasterStats, depth: List<float64>, size: int64, light_vp: Mat4, shadow_on: bool, ambient: float64) -> void
// wx/wy/wz = 世界坐标（供阴影用），lx/ly/lz = 光空间 NDC（顶点阶段算一次，片元阶段只插值+查表）。draw_triangle 保留旧签名，内部委托关闭阴影的 draw_triangle_shadow。
pub fn draw_line(img: Image, x0: int64, y0: int64, x1: int64, y1: int64, color: int64) -> void
pub fn project(cam: Camera, vp: Mat4, p: Vec3, w: int64, h: int64) -> Vec4

// Shade.wang
pub fn lambert(n: Vec3, light_dir: Vec3, intensity: float64, ambient: float64) -> float64
pub fn diffuse(n: Vec3, light_dir: Vec3, intensity: float64) -> float64   // 只算漫反射；ambient 由片元阶段在阴影相乘之后加
pub fn shade_color(base: int64, k: float64) -> int64

// Shadow.wang
pub fn build_light_vp(light: Light) -> Mat4
pub fn shadow_depth_pass(scene: Scene, light: Light, size: int64) -> List<float64>
pub fn shadow_sample(depth: List<float64>, size: int64, nx: float64, ny: float64, lz: float64) -> float64
pub fn shadow_factor(depth: List<float64>, size: int64, light_vp: Mat4, world: Vec3) -> float64
// shadow_sample 返回 PCF lit 分数 [0,1]（2x2 四点平均），不再是 0/1。uv 越界按 lit 处理。
// shadow_factor 签名不变，内部委托 shadow_sample（保留给需要世界坐标的调用方）。

// Pipeline.wang
pub class RenderStats { triangles: int64; drawn: int64; culled: int64; pixels: int64; shadow_texels: int64; ms_setup: int64; ms_raster: int64; }
pub fn render_stats_new() -> RenderStats
pub fn render_scene(scene: Scene, cam: Camera, img: Image, stats: RenderStats) -> void
pub fn render_ortho(sc: Scene, cam: Camera, img: Image, stats: RenderStats, verticalSize: float64) -> bool
// raster.draw_projected takes draw_triangle_textured arguments plus a final ortho:bool.
// Orthographic vertices use inv_w = 1 and z = signed forward distance.

// Backend.wang
pub fn backend_names() -> List<string>          // ["soft","vulkan","metal","webgpu"]
pub fn backend_status(name: string) -> string   // "implemented" | "blocked: <reason>"
pub fn backend_select(name: string) -> string   // "" on success, error text otherwise. Must never silently downgrade.

// graphics/Vulkan.wang
pub class ProbeInfo { available: bool; device_name: string; api_version: int64; vram_mb: float64; reason: string; }
pub fn Probe() -> ProbeInfo                     // Windows and Linux hardware discovery
pub fn OffscreenLinked() -> bool               // reports loader availability only
pub fn Linked() -> bool                        // Win32 compatibility paths
pub fn DrawTriangleProbe(width: int64, height: int64) -> DrawProbe
pub fn SpvFingerprint(name: string) -> ProbeInfo
pub fn ValidateSpv(hex: string, expected_len: int64, expected_hash: string) -> string
```

### 4.4 `ui/*.wang`

- `GestureNew` 创建触点状态。`GestureEnd` 将抬起位置计入轻点容差，`GestureMove` 记录是否曾超出容差。双指转回单指时，剩余触点以当前位置作为拖动起点，此次手势保留取消轻点与长按的状态。坐标和单调时间必须为有限数值。含非有限值的 `GestureEnd` 只结束对应触点，其他无效输入不改变状态。

```wang
// Text.wang
pub fn glyph_rows(ch: string) -> List<int64>    // 7 rows, 5 bits each, ASCII 32..126, 0 otherwise
pub fn text_width(size: int64, s: string) -> int64
pub fn draw_text(img: Image, x: int64, y: int64, size: int64, color: int64, s: string) -> void

// Atlas.wang
pub class AtlasEntry { id: int64; x: int64; y: int64; w: int64; h: int64; }
pub class Atlas { size: int64; entries: List<AtlasEntry>; cursor_x: int64; cursor_y: int64; row_h: int64; }
pub fn atlas_new(size: int64) -> Atlas
pub fn atlas_add(atlas: Atlas, id: int64, w: int64, h: int64) -> AtlasEntry
pub fn atlas_find(atlas: Atlas, id: int64) -> AtlasEntry

// AtlasPack.wang (optional, multi-page MaxRects/BSSF; docs/atlas-pack.md)
pub class PackItem { id: int64; w: int64; h: int64; }
pub class PackedRect { id: int64; page: int64; x: int64; y: int64; w: int64; h: int64; rotated: bool; }
pub class PackOptions { width: int64; height: int64; padding: int64; border: int64; allowRotate: bool; maxPages: int64; }
pub class PackResult { ok: bool; error: string; rects: List<PackedRect>; unplacedIds: List<int64>; pageCount: int64; usedArea: int64; capacityArea: int64; pageWidth: int64; pageHeight: int64; }
pub fn PackOptionsNew(width: int64, height: int64) -> PackOptions   // padding=1, border=0, allowRotate=true, maxPages=1
pub fn Pack(items: List<PackItem>, opts: PackOptions) -> PackResult
pub fn PackFind(res: PackResult, id: int64) -> PackedRect          // missing -> id=-1, page=-1
pub fn PackUtilization(res: PackResult) -> float64
pub fn PackToJson(res: PackResult) -> string

// AtlasImage.wang (optional; compose RGBA pages + Spine atlas text; docs/atlas-pack.md)
pub class SpriteBitmap { id: int64; w: int64; h: int64; rgba: List<int64>; }
pub fn SpriteBitmapNew(id: int64, w: int64, h: int64, rgba: List<int64>) -> SpriteBitmap
pub class PageBitmap { w: int64; h: int64; rgba: List<int64>; }
pub class AtlasBuild { ok: bool; error: string; res: PackResult; pages: List<PageBitmap>; }
pub fn Compose(res: PackResult, sprites: List<SpriteBitmap>) -> AtlasBuild
pub fn PagePng(page: PageBitmap) -> List<int64>             // RGBA PNG bytes (color type 6)
pub fn RegionName(id: int64) -> string                       // "s<id>"
pub class AtlasTextResult { ok: bool; error: string; text: string; }
pub fn SpineAtlasText(res: PackResult, pageNames: List<string>) -> AtlasTextResult
pub fn SpineAtlasTextNamed(res: PackResult, pageNames: List<string>, regionNames: Map<int64, string>) -> AtlasTextResult

// Png.wang
pub fn EncodeRgba(width: int64, height: int64, rgba: List<int64>) -> List<int64>  // color type 6, non-premultiplied

// Batch.wang
pub class UiVertex { x: float64; y: float64; u: float64; v: float64; color: int64; alpha: int64; }
pub class DrawBatch { atlas_id: int64; start: int64; count: int64; additive: bool; }
pub class BatchBuilder { verts: List<UiVertex>; batches: List<DrawBatch>; dirty: bool; rebuilds: int64; }
pub fn batch_new() -> BatchBuilder
pub fn batch_begin(b: BatchBuilder)                     // marks dirty, clears
pub fn batch_quad(b: BatchBuilder, x: float64, y: float64, w: float64, h: float64, color: int64, atlas_id: int64)
pub fn batch_tinted_quad(b: BatchBuilder, x: float64, y: float64, w: float64, h: float64, color: int64, atlas_id: int64, alpha: int64, additive: bool)
pub fn batch_flush(b: BatchBuilder, img: Image) -> int64  // adjacent atlas_id + additive runs, start and count in vertices
pub fn batch_stats(b: BatchBuilder) -> string

// Event.wang
pub class Pointer { x: int64; y: int64; down: bool; pressed: bool; released: bool; }
pub class UiEvent { target_id: int64; kind: string; }   // kind: hover|press|click|drag|none
pub fn IsFinite(value: float64) -> bool
pub fn RectIsFinite(x: float64, y: float64, w: float64, h: float64) -> bool
pub fn HitRect(px: int64, py: int64, x: float64, y: float64, w: float64, h: float64) -> bool
pub fn Dispatch(pointer: Pointer, ids: List<int64>, rects: List<Rect>) -> UiEvent

// Canvas.wang
pub class RectTransform { anchor_min: Vec2; anchor_max: Vec2; offset_min: Vec2; offset_max: Vec2; pivot: Vec2; pixelAligned: bool; z: float64; }
pub class Canvas { w: int64; h: int64; scale: float64; }
pub fn rt_fill() -> RectTransform                        // stretch anchors
pub fn rt_anchored(min: Vec2, max: Vec2, off_min: Vec2, off_max: Vec2) -> RectTransform // snapshots each Vec2 independently
pub fn rt_solve(canvas: Canvas, parent: Rect, rt: RectTransform) -> Rect

// Widgets.wang
pub class Widget { id: int64; kind: string; rect: Rect; color: int64; text: string; visible: bool; }
pub fn widget_new(id: int64, kind: string, rect: Rect, color: int64, text: string) -> Widget
pub fn widget_image(id: int64, rect: Rect, color: int64) -> Widget
pub fn widget_button(id: int64, rect: Rect, color: int64, text: string) -> Widget
pub fn widget_text(id: int64, rect: Rect, color: int64, text: string) -> Widget
pub fn widgets_draw(b: BatchBuilder, img: Image, ws: List<Widget>, pointer: Pointer) -> int64

// VirtualList.wang（native 虚拟化列表；行复用池 + 可见区裁剪 + 索引访问器）
pub interface VirtualSource { fn Count() -> int64; fn Label(i: int64) -> string; fn RowHeight(i: int64) -> float64; }
pub class VirtualRow { index: int64; rect: Rect; label: string; color: int64; }
pub class VirtualList { view: Rect; source: VirtualSource; variable: bool; fixed_h: float64; spacing: float64; estimate_h: float64; scroll: float64; velocity: float64; pool: List<VirtualRow>; first: int64; last: int64; cache: List<float64>; first_top: float64; refilled: int64; }
pub fn VlNew(view: Rect, source: VirtualSource, variable: bool, fixed_h: float64, spacing: float64, estimate_h: float64) -> VirtualList
pub fn VlPoolSize(vl: VirtualList) -> int64                   // 已分配槽位数（回收不缩容）
pub fn VlBoundCount(vl: VirtualList) -> int64                 // 当前绑定的槽位数
pub fn VlFirst(vl: VirtualList) -> int64
pub fn VlLast(vl: VirtualList) -> int64
pub fn VlTotalHeight(vl: VirtualList) -> float64
pub fn VlMaxOffset(vl: VirtualList) -> float64
pub fn VlScrollbarVisible(vl: VirtualList) -> bool
pub fn VlRowRect(vl: VirtualList, index: int64) -> Rect
pub fn VlRetainedBytes(vl: VirtualList) -> int64              // 引擎侧记账留存字节（非宿主 RSS）
pub fn VlRetainedMb(vl: VirtualList) -> float64
pub fn VlScrollToIndex(vl: VirtualList, i: int64, align: string)  // align: top|center|bottom
pub fn VlSetVelocity(vl: VirtualList, v: float64)
pub fn VlStep(vl: VirtualList)                               // 速度推进、惯性衰减、边界和复用池更新
pub fn VlDraw(vl: VirtualList, b: BatchBuilder)               // 裁入视口后提交同一批次
```

VirtualList 持有视口与数据源。数据源缩短时，高度统计忽略被移除的行，更新时释放其缓存。列表清空时复位滚动和惯性。固定正行高、非负间距的跳转直接定位首行。行背景裁到视口，文字按原排版位置提交视口内的完整字形。

无效或折叠的 VirtualList 视口解除可见行绑定并停止惯性。恢复后用原滚动位置重新布局。裁切规则复用 `ScrollView.ClipRect`。

可变行高按实测高度确定可见末行。`VlScrollToIndex` 在计算居中和底部位置前测量目标行及覆盖视口所需的邻行。无效高度回退到估计值。矩形未变化时复用当前行矩形。

`ScrollView` 的 `SvStep` 接受秒数。`SvPointerDown`、`SvPointerMove`、`SvWheel`、`SvScrollTo` 和 `SvStep` 忽略非有限输入。有效的 `SvWheel` 和 `SvScrollTo` 结束正在进行的拖动。`ClipRect` 与 `Intersects` 将无效边界视为空裁切。详见[滚动视图](ui.md#滚动视图输入与裁切)。

### 4.5 `camera/VirtualCamera.wang`

Cinemachine-style virtual cameras. Deterministic: `vcam_tick(v, dt)` reads no wall clock and no random source.

```wang
pub class Shot { position: Vec3; look: Vec3; up: Vec3; fov: float64; near: float64; far: float64; ortho: bool; ortho_size: float64; }
pub class Damp1 { value: float64; velocity: float64; }
pub class VirtualCamera { id: int64; name: string; active: bool; priority: int64; follow: Vec3; look_at: Vec3; has_follow: bool; has_look: bool; offset: Vec3; aim_offset: Vec3; pos: Vec3; look: Vec3; vel_pos: Vec3; vel_look: Vec3; damping: Vec3; dead_w: float64; dead_h: float64; fov: float64; near: float64; far: float64; ortho: bool; ortho_size: float64; impulse: Vec3; impulse_decay: float64; }
pub class CameraBrain { vcams: List<VirtualCamera>; active_id: int64; out: Shot; prev: Shot; has_out: bool; has_prev: bool; blend_time: float64; blend_elapsed: float64; blend_style: string; switches: int64; }

pub fn smooth_damp(current: float64, target: float64, velocity: float64, smooth_time: float64, dt: float64) -> Damp1
pub fn vcam_new(id: int64, name: string) -> VirtualCamera
pub fn vcam_set_follow(v: VirtualCamera, p: Vec3)
pub fn vcam_set_look_at(v: VirtualCamera, p: Vec3)
pub fn vcam_set_offset(v: VirtualCamera, p: Vec3)
pub fn vcam_set_aim_offset(v: VirtualCamera, p: Vec3)
pub fn vcam_set_damping(v: VirtualCamera, x: float64, y: float64, z: float64)
pub fn vcam_set_dead_zone(v: VirtualCamera, w: float64, h: float64)
pub fn vcam_set_priority(v: VirtualCamera, p: int64)
pub fn vcam_set_active(v: VirtualCamera, on: bool)
pub fn vcam_snap(v: VirtualCamera)                              // jump to targets, clear spring velocity
pub fn vcam_add_impulse(v: VirtualCamera, x: float64, y: float64, z: float64)
pub fn vcam_tick(v: VirtualCamera, dt: float64)                 // deterministic; no allocation
pub fn vcam_shot(v: VirtualCamera) -> Shot
pub fn shot_lerp(a: Shot, b: Shot, t: float64) -> Shot
pub fn shot_to_camera(s: Shot) -> scene.Camera                 // bridge to the software renderer
pub fn brain_new() -> CameraBrain
pub fn brain_add(b: CameraBrain, v: VirtualCamera)
pub fn brain_find(b: CameraBrain, id: int64) -> int64           // -1 when missing
pub fn brain_get(b: CameraBrain, id: int64) -> VirtualCamera    // sentinel id=-1 when missing
pub fn brain_set_active(b: CameraBrain, id: int64)
pub fn brain_tick(b: CameraBrain, dt: float64) -> Shot          // select -> tick -> blend
pub fn brain_blending(b: CameraBrain) -> bool
pub fn brain_stats(b: CameraBrain) -> string
```

### 4.6 `editor/SceneIoYaml.wang`

```wang
pub fn doc_to_yaml(d: Doc) -> string      // Doc from editor/SceneIo.wang
pub fn doc_from_yaml(text: string) -> Doc
pub fn yaml_save(d: Doc, path: string) -> int64
pub fn yaml_load(path: string) -> Doc
```

Pure Wang writer **and** subset reader; the builtin `Yaml.Parse` is deliberately not used (its AOT runtime is a minimal flat parser, the interpreter's is full serde_yaml). Interpreter and native AOT therefore produce identical results. `editor/SceneIo.wang` exports `mesh_kind_of` for this module.

### 4.7 `core/Component.wang` + `camera/CameraComponent.wang`

```wang
// core/Component.wang
pub interface Component {
    fn Kind() -> string; fn Entity() -> int64; fn Enabled() -> bool; fn SetEnabled(on: bool);
    fn Tick(dt: float64);
    fn PropCount() -> int64; fn PropName(i: int64) -> string;
    fn PropF64(i: int64) -> float64; fn SetPropF64(i: int64, value: float64) -> bool;
    fn ToData() -> string;
}
pub class NullComponent implements Component { id: int64; }
pub class ComponentRegistry { items: ComponentList; attached: int64; detached: int64; replaced: int64; ticks: int64; }
pub fn RegNew() -> ComponentRegistry
pub fn RegAttach(r: ComponentRegistry, c: Component) -> int64      // replace-in-place on same (entity, kind)
pub fn RegDetach(r: ComponentRegistry, entity: int64, kind: string) -> bool
pub fn RegFind(r: ComponentRegistry, entity: int64, kind: string) -> int64   // -1 when absent
pub fn RegHas(r: ComponentRegistry, entity: int64, kind: string) -> bool
pub fn RegGet(r: ComponentRegistry, entity: int64, kind: string) -> Component // NullComponent when absent
pub fn RegAt(r: ComponentRegistry, i: int64) -> Component
pub fn RegCount(r: ComponentRegistry, entity: int64) -> int64
pub fn RegCountKind(r: ComponentRegistry, kind: string) -> int64
pub fn RegEntities(r: ComponentRegistry) -> List<int64>
pub fn RegKinds(r: ComponentRegistry, entity: int64) -> List<string>
pub fn RegTick(r: ComponentRegistry, dt: float64)
pub fn RegSnapshot(r: ComponentRegistry) -> List<string>          // hot-reload portable text
pub fn RegClear(r: ComponentRegistry)
pub fn RegStats(r: ComponentRegistry) -> string
pub fn Fmt6(v: float64) -> string
pub fn IText(v: int64) -> string

// camera/CameraComponent.wang
pub class CameraComponent implements Component { ent: int64; on: bool; owner: Rc<VirtualCamera>; cam: VirtualCamera; }
pub fn CameraComponentNew(entity: int64, cam: VirtualCamera) -> CameraComponent
pub fn CameraAttach(r: ComponentRegistry, entity: int64, cam: VirtualCamera) -> int64
pub fn CameraComponentRestore(line: string) -> CameraComponent
```

CameraComponent props: 0-2 `follow_x/y/z` (writable), 3 `fov` (writable), 4 `priority` (writable), 5-7 `x/y/z` resolved position (read-only).

### 4.8 `scene/Prefab.wang`

```wang
pub class PrefabEntity { local_id: int64; name: string; mesh: Mesh; visible: bool; position: Vec3; rotation: Vec3; scale: Vec3; albedo: int64; asset: string; }
pub class NestedPrefab { local_id: int64; child: Prefab; offset: Vec3; }
pub class Prefab { name: string; entities: List<PrefabEntity>; children: List<NestedPrefab>; }
pub class InstanceEntity { local_id: int64; live_id: int64; asset_handle: int64; asset_path: string; }
pub class Override { local_id: int64; field: string; x: float64; y: float64; z: float64; v: int64; }
pub class PrefabInstance { prefab_name: string; entries: List<InstanceEntity>; overrides: List<Override>; next_id: int64; }
pub class PrefabDiff { added: int64; modified: int64; removed: int64; assets_swapped: int64; }

pub fn prefab_new(name: string) -> Prefab
pub fn prefab_from_scene(sc: Scene, name: string) -> Prefab          // local_id = entity id
pub fn prefab_add(p: Prefab, local_id: int64, name: string, mesh: Mesh, pos: Vec3, albedo: int64) -> PrefabEntity
pub fn prefab_add_nested(p: Prefab, local_id: int64, child: Prefab, offset: Vec3)
pub fn prefab_flatten(p: Prefab) -> Prefab          // nested -> flat keys; top-level ids unchanged
pub fn prefab_find(p: Prefab, local_id: int64) -> int64              // -1 when absent
pub fn prefab_set_asset(p: Prefab, local_id: int64, path: string) -> bool
pub fn prefab_asset(p: Prefab, local_id: int64) -> string
pub fn prefab_next_id(sc: Scene) -> int64
pub fn instance_find(inst: PrefabInstance, local_id: int64) -> int64
pub fn scene_find(sc: Scene, id: int64) -> int64
pub fn diff_new() -> PrefabDiff
pub fn diff_add(acc: PrefabDiff, d: PrefabDiff)
pub fn prefab_instantiate(p: Prefab, sc: Scene, mgr: AssetManager, first_id: int64) -> PrefabInstance
pub fn prefab_apply(p: Prefab, inst: PrefabInstance, sc: Scene, mgr: AssetManager) -> PrefabDiff
pub fn prefab_apply_all(p: Prefab, insts: List<PrefabInstance>, sc: Scene, mgr: AssetManager) -> PrefabDiff
pub fn instance_override_count(inst: PrefabInstance) -> int64
pub fn instance_set_vec(inst: PrefabInstance, local_id: int64, field: string, v: Vec3) -> bool   // field: position|rotation|scale
pub fn instance_set_int(inst: PrefabInstance, local_id: int64, field: string, value: int64) -> bool // field: albedo|visible
pub fn instance_clear_override(inst: PrefabInstance, local_id: int64, field: string) -> bool
```

Asset rule: a non-empty template `asset` path is authoritative (changed path releases the old handle and loads the new one); an empty path means unmanaged, so the instance keeps its current asset.

### 4.9 `core/TextureBc.wang` + `assets/Texture.wang`

```wang
// core/TextureBc.wang - BC1 (DXT1)
pub fn rgb565(r8: int64, g8: int64, b8: int64) -> int64
pub fn rgb565_r(c: int64) -> int64
pub fn rgb565_g(c: int64) -> int64
pub fn rgb565_b(c: int64) -> int64
pub fn block_palette(c0: int64, c1: int64) -> List<int64>
pub fn encode_block(px: List<int64>) -> List<int64>        // 16 packed RGB -> 8 bytes
pub fn decode_block(bytes: List<int64>) -> List<int64>     // 8 bytes -> 16 packed RGB
pub fn block_mae(a: List<int64>, b: List<int64>) -> float64
pub fn encode_image(img: Image) -> List<int64>
pub fn decode_image(bytes: List<int64>, w: int64, h: int64) -> Image
pub fn image_mae(a: Image, b: Image) -> float64
pub fn bc1_size(w: int64, h: int64) -> int64
pub fn raw_size(w: int64, h: int64) -> int64
pub fn compression_ratio(w: int64, h: int64) -> float64

// assets/Texture.wang
pub class TextureAsset { path: string; w: int64; h: int64; format: string; handle: int64; data: List<int64>; }
pub class TextureStore { mgr: AssetManager; textures: List<TextureAsset>; }
pub fn store_new() -> TextureStore
pub fn tex_load(st: TextureStore, img: Image, path: string) -> int64   // cached by path
pub fn tex_count(st: TextureStore) -> int64
pub fn tex_path(st: TextureStore, i: int64) -> string
pub fn tex_format(st: TextureStore, i: int64) -> string
pub fn tex_refs(st: TextureStore, i: int64) -> int64
pub fn tex_bytes(st: TextureStore, i: int64) -> int64
pub fn tex_ratio(st: TextureStore, i: int64) -> float64
pub fn tex_disk_reads(st: TextureStore) -> int64
pub fn tex_decode(st: TextureStore, i: int64) -> Image
pub fn tex_release(st: TextureStore, i: int64)
pub fn tex_swap(st: TextureStore, i: int64, img: Image) -> int64     // keeps path/handle/refcount
```

// core/Texture.wang - sampled BC1 texture
```wang
pub class Texture { w: int64; h: int64; data: List<int64>; }
pub fn texture_none() -> Texture
pub fn texture_from_bc1(w: int64, h: int64, data: List<int64>) -> Texture
pub fn texture_is_empty(t: Texture) -> bool
pub fn texture_sample(t: Texture, u: float64, v: float64) -> int64   // nearest, repeat wrap, packed RGB

// render/Raster.wang - textured entry added (draw_triangle_shadow unchanged)
pub fn draw_triangle_textured(img: Image, a: Vertex, b: Vertex, c: Vertex, flat: int64, stats: RasterStats, depth: List<float64>, size: int64, light_vp: Mat4, shadow_on: bool, ambient: float64, tex: Texture) -> void

// graphics/Vulkan.wang
pub fn draw_texture_probe_fmt(width: int64, height: int64, tx_bits: int64, tex_format: int64, tex_data: List<int64>) -> UboProbe
```

// core/TextureBc7.wang - BC7 mode 6
pub class BitWriter { bits: List<int64>; }
pub class BitReader { bits: List<int64>; pos: int64; }
pub fn bw_new() -> BitWriter
pub fn bw_put(w: BitWriter, value: int64, count: int64)
pub fn bw_bytes(w: BitWriter) -> List<int64>
pub fn br_new(bytes: List<int64>) -> BitReader
pub fn br_get(r: BitReader, count: int64) -> int64
pub fn bc7_encode_block(px: List<int64>) -> List<int64>   // 16 packed RGB -> 16 bytes
pub fn bc7_decode_block(bytes: List<int64>) -> List<int64>
pub fn bc7_is_mode6(bytes: List<int64>) -> bool
pub fn bc7_size(w: int64, h: int64) -> int64
pub fn bc7_encode_image(img: Image) -> List<int64>
pub fn bc7_decode_image(bytes: List<int64>, w: int64, h: int64) -> Image
pub fn bc7_image_mae(a: Image, b: Image) -> float64

// core/TextureEtc2.wang
pub fn etc2_mode(bytes: List<int64>) -> string        // individual|differential|t|h|planar
pub fn etc2_block_valid(bytes: List<int64>) -> bool
pub fn etc2_decode_block(bytes: List<int64>) -> List<int64>
pub fn etc2_size(w: int64, h: int64) -> int64
pub fn etc2_decode_image(bytes: List<int64>, w: int64, h: int64) -> Image
pub fn etc2_encode_block(px: List<int64>) -> List<int64>
pub fn etc2_encode_image(img: Image) -> List<int64>
pub fn etc2_image_mae(a: Image, b: Image) -> float64

// core/Texture.wang
pub fn texture_from_etc2(w: int64, h: int64, data: List<int64>) -> Texture

// core/TextureAstc.wang (void-extent slice)
pub fn astc_block_bytes() -> int64
pub fn astc_size(w: int64, h: int64) -> int64
pub fn astc_is_void_extent(bytes: List<int64>) -> bool
pub fn astc_decode_block(bytes: List<int64>) -> List<int64>          // packed RGB
pub fn astc_decode_block_rgba(bytes: List<int64>) -> List<int64>     // packed r<<24|g<<16|b<<8|a
pub fn astc_decode_block_hdr16(bytes: List<int64>) -> List<int64>    // 64 FP16 bit patterns (16 texels x RGBA)
pub fn astc_decode_block_hdr(bytes: List<int64>) -> List<float64>    // 64 float64; non-finite halves map to 0.0
pub fn astc_void_extent_encode(r: int64, g: int64, b: int64, a: int64) -> List<int64>
pub fn astc_encode_image(img: Image) -> List<int64>
pub fn astc_decode_image(bytes: List<int64>, w: int64, h: int64) -> Image
pub fn astc_encode_block(px: List<int64>) -> List<int64>        // 16 packed RGB -> 16 bytes
pub fn astc_encode_image(img: Image) -> List<int64>
pub fn astc_infill_weights(wx: int64, wy: int64, plane: List<int64>) -> List<int64>   // weight grid -> 4x4 texel weights

// core/Texture.wang
pub fn texture_from_astc(w: int64, h: int64, data: List<int64>) -> Texture        // 16-byte blocks

// ASTC header parsing (foundation for weight-grid modes)
pub class AstcHeader { valid: bool; is_constant: bool; weight_x: int64; weight_y: int64; dual_plane: bool; }
pub fn astc_header(bytes: List<int64>) -> AstcHeader
pub fn astc_ise_bitcount(count: int64, q: int64) -> int64
pub fn astc_ise_decode(bytes: List<int64>, bit_offset: int64, count: int64, q: int64) -> List<int64>
pub fn astc_weight_value(q: int64, index: int64) -> int64
pub class AstcWeights { valid: bool; weight_x: int64; weight_y: int64; dual_plane: bool; quant_mode: int64; plane1: List<int64>; plane2: List<int64>; }
pub fn astc_decode_weights(bytes: List<int64>) -> AstcWeights   // weight-grid order, 0..64, before infill

// core/TextureAstcWeights.wang
pub fn weight_levels(q: int64) -> int64              // 2,3,4,5,6,8,10,12,16,20,24,32
pub fn weight_unquant(q: int64, v: int64) -> int64   // 0..64, exact ASTC table
```

### 4.10 `tools/ToolRegistry.wang` + `editor/EditorTools.wang` + `AgentCli.wang`

引擎内置工具面，AI/编辑器自动化统一走引擎 CLI（`docs/agent-cli.md`）；无独立 MCP server / transport 进程。

```wang
pub interface ToolExecutor { fn Execute(name: string, args: json) -> json; }
pub interface ResourceReader { fn Read(uri: string) -> string; }
pub class ToolDef { name: string; title: string; description: string; input_schema: json; }
pub class ResourceDef { uri: string; name: string; description: string; mime_type: string; }
pub class ToolRegistry { tools: List<ToolDef>; resources: List<ResourceDef>; calls: int64; rejected: int64; }
pub fn RegistryNew() -> ToolRegistry
pub fn ToolRegister(r: ToolRegistry, name: string, title: string, description: string, schema: json) -> bool
pub fn ToolUnregister(r: ToolRegistry, name: string) -> bool
pub fn ToolFind(r: ToolRegistry, name: string) -> int64
pub fn ToolCount(r: ToolRegistry) -> int64
pub fn ToolNames(r: ToolRegistry) -> List<string>
pub fn CallTool(r: ToolRegistry, name: string, args: json, exec: ToolExecutor) -> json
pub fn ReadResource(r: ToolRegistry, uri: string, reader: ResourceReader) -> json
pub fn PropInt(desc: string) -> json                     // also PropNum / PropStr / PropBool
pub fn SchemaObject(props: json, required: json) -> json
pub fn SchemaEmpty() -> json
pub fn ToolOk() -> json
pub fn ToolError(message: string) -> json
pub fn ToolDescriptors(r: ToolRegistry) -> json
pub fn ResourceDescriptors(r: ToolRegistry) -> json
pub fn RegistryStats(r: ToolRegistry) -> string
pub fn ResourceRegister(r: ToolRegistry, uri: string, name: string, description: string, mime: string) -> bool
pub fn ResourceFind(r: ToolRegistry, uri: string) -> int64
pub fn ResourceCount(r: ToolRegistry) -> int64

// editor/EditorTools.wang
pub class EditorExecutor implements ToolExecutor { st: EditorState; }
pub fn EditorTools() -> ToolRegistry
pub fn EditorExecutor(st: EditorState) -> EditorExecutor
pub fn EditorResourceReader(st: EditorState) -> EditorResourceReader

// AgentCli.wang
pub fn CliRun(args: [string]) -> string
```

`data set-int <path.asset> <field> <integer> [assets/<group>.catalog.json]` 从项目工作目录编辑已有 int 字段，返回 JSON 的 ok、path、guid、field、value、sha256 和可选 catalog，失败返回 ok=false 与 error。见 [DataAsset 编辑约束](agent-cli.md#修改-dataasset-整数)。WAL1 允许摘要键后缀 `.asset`，索引格式保持不变。

`agent/DataCommand.wang` 的 `HasEdits(items: json) -> bool` 检测文件编辑。`Batch(items: json) -> string` 接受纯 data.set-int 数组，返回同序 JSON 结果。path、field、value 和 catalog 均为必填字符串。预检失败时其余项 skipped=true。文件逐项写入。见 [批量编辑](agent-cli.md#批量编辑-dataasset)。

`tools/asset-library.ps1` 的 verify 和 import 可用 `-RequireGuid` 要求全部引用带 GUID。import 可用 `-ExpectedIndexSha256` 锁定待生成的 WAL1 索引摘要。ChronoArena 的 `preview-combat` 返回 ok、damage、hitStopTicks、indexSha256，`import-combat` 按同一规则校验并切换索引。两者都接受可选 `-Batch`。见 [本地预览](../examples/ChronoArena/EnemyData.md)。

ChronoArena 的 `run.ps1 -Mode acceptance` 输出一行 JSON。strictBuild 要求 strictCheck、nativeBuild 和 inputsStable 均为 true。automatedPassed 还要求 rollback、replay480 和 focusAndMappedReconnect 通过，失败返回非零。physicalInput、displayLatency、sustained120Hz 单列为 unverified。诊断位置按 engine、lockedGui、stdlib 和 unclassified 分组。见 [验收入口与证据](../examples/ChronoArena/Ownership.md)。

该入口还要求 modeRead、hostSample、finalComposite、sameOutputMode 通过。hostProbe 和 compositeProbe 来自两个独立进程。presentWaitUs、gpuCompletionUs、displayIntervalUs、missedRefreshes 没有实际时间戳时为 null。photosensitivityAnalysis 为 unavailable、measured 或 failed，failed 会阻止自动验收，photosensitivityCompliance 保持 unverified。可用 BE_FFMPEG 指定本机可执行文件。见[输出验收](../examples/ChronoArena/Output.md)。

ChronoArena 的 `run.ps1 -Mode stress` 接受 `-Enemies 3..96`、`-Rounds 4..24`、`-Flash 0|50`，默认 24、12、0。示例内部 `Arena.DrawMelee(v,scene,prior,state,alpha,squad)` 接收完整的 Melee.Encounter，`Arena.WithCapacity` 在预热前按敌人数分配顶点缓冲。默认玩家和三敌人模式保留原容量。帧间隔、present 调用均为 CPU 计时，GPU 完成与显示间隔不可用。见[压力回放](../examples/ChronoArena/Pressure.md)。

ChronoArena 的 `run.ps1 -Mode pressure-proof` 单独验证 3、15、17、18 敌人的预录输入和 Apple M4 原生 1280×720 参考帧。固定使用五个取样 tick，不接受压力参数。渲染器不符或摘要错误会返回非零。此探针不进入正常玩家，也不提供性能结果。见[压力画面验收](../examples/ChronoArena/GeometryAB.md)。

ChronoArena 的 [Session](../examples/ChronoArena/src/Session.wang) 通过 Poll(window,device,mask,us) 或 Feed(tokens,device,mask,us) 返回 FixedStepper 接收的 MS_Q 整数时间。未接入设备传 (-1,0)。暂停及恢复首帧返回 0。每个已放行的固定步调用一次 Step(state)。独立 `-Mode focus-probe` 只验证 AppKit 双窗口和映射掩码，见[测试边界](../examples/ChronoArena/Acceptance.md)。

ChronoArena 的[物理按钮映射](../examples/ChronoArena/ActionMapping.md) 与八位掩码入口共用公共 `Actions.ActionMap`。以下新增接口限本示例。

- `ActionBindings.Defaults() / Decode(raw:string) / Load(root:string) -> Profile` 返回 ok、error 及经验证的键表。Key、Button 以逻辑名查询主绑定。Keyboard、Gamepad 各建独立动作映射。可选 controls.json 位于运行根，历史回放固定默认表。
- `ControllerSource.New() / Inactive() -> Source`。macOS 交互玩家在前台 Poll，读取 device、buttons、status、connected，Blur 清理轴迟滞，Close 释放所持引用。device 为连接代次，-1 表示无设备。
- `Session.WithProfile(profile) -> Session`。`FeedButtons(tokens:List<string>,device:int64,buttons:List<string>,us:int64) -> int64` 和 `PollSource(v:gui.Ui,host:ControllerSource.Source,us:int64) -> int64` 同步标记两设备采集顺序，返回 MS_Q。采集不推进战斗。Step 每次只消费最早的非空组。Controls.PendingReset() 包括尚未轮到的重置，Pad.ResetPending(keyboard) 只判断当前步。LeaveDuel 放弃设备选择并重建基线。Renderer.Configure(profile,pad) 更新提示。
- `Controls.CompleteDodge(other: Controls, ordinal: int64)` 只补当前采集序号中没有方向的单侧闪避，取另一设备同次采集的移动方向。Session 在已稳定连接的两端输入完成后调用。后续采集保留已入队方向。
- 庭院示例的 `OrbitScene.Play.Tick` 在取队列首项前调用 `Controls.DiscardDodgeAndParry()`，移除本模式不支持的闪避和弹反。转向、拾取及重置仍按原采集顺序。战斗输入沿用原队列。
- Combat.State 新增 queuedFollowup 和 queuedFinisher 两个 int64，已提交的按键独立计时，随快照复制，非空时参与回放哈希。行动停顿与全局时缓的未推进步不消耗寿命。

[Occlusion.WallBlocks](../src/camera/Occlusion.wang) 的参数依次为 eyeX、eyeY、eyeZ、aimX、aimY、aimZ、x0、z0、x1、z1、height、padding，均为 float64。返回 bool，检测闭线段是否接触沿六面扩展的轴对齐包围盒，原始高度从 0 到 height。负高度或负扩展量返回 false。

[Canvas.ReferenceScale](../src/ui/Canvas.wang) 接收 w、h、refW、refH 四个 int64，返回 float64 的较小轴比例。尺寸无效时返回 0，RtSolve 的像素偏移语义不变。

[Demo3D 原生入口](../examples/ChronoArena/Orbit.md) 使用 ChronoArena 的 `-Mode demo3d` 和 `-Mode demo3d-proof`。示例内部复用 Arena.Batch 的 At、V、Reset、Hull、Tile、Ring，SetProjection(view, vp) 写入列主序矩阵，Submit(ui, view) 提交绘制，缓冲仍由 Arena.Release 释放。

[ChronoArena 输入分项](../examples/ChronoArena/InputProfile.md) 的 `-Mode input-profile` 和 `-Mode input-profile-single` 固定 18 敌人、300 帧预热和 300 帧采样。后者仅在测量进程中尝试单窗口判断。两个模式均输出 split 阶段微秒统计及 peak_host、peak_frame 同帧明细。FrameProfile.Series(size: int64) 返回预分配的 List<int64>，Stage(values: List<int64>, label: string) 在测量后报告分位数。

`scene/DataAssetYaml.wang` 的 `Read(text) -> Document` 每次分配独立字段，`Write(document) -> string` 保留字段顺序与六位小数。入口负责先验证数字格式和业务范围。原 `scene/DataAsset.wang` 的 DataAsset 与 Db 系列签名保持不变，注册者与 DbAsset 持有者共享热重载后的对象。

`CallTool` 拒绝未知工具与非对象参数（返回 `{ok:false,error}`，不进入执行器）；`ReadResource` 返回 `{ok:true,uri,mimeType,text}`。CLI 子命令：`tools` / `resources` / `resource <uri>` / `stats` / `call <tool> [json-args]` / `batch <json-array>` / `pack [text]`。
`editor/PrefabComposer.wang` 公开 `Schema() -> json` 和 `Compose(st: EditorState, args: json) -> json`。`editor.prefab.compose` 将 `name`、`gameObjects`、可选 `offset` 和 `dryRun` 转为一组普通实体，返回 `firstId`、按输入顺序的 `mapping[{localId,id}]` 与 `selected`。可选整数 `expectFirstId` 与当前 `firstId` 不符时返回错误和当前值，保留场景、选择与历史。只允许编辑模式，整组写入一条 `prefab` 历史。输入限制与示例见 [Agent CLI](agent-cli.md#拼装-prefab)。

`EditorTryMove(st: EditorState, dx: float64, dy: float64, dz: float64) -> bool` 校验目标位置在场景序列化范围内，吸附后再次校验。失败时保留场景和撤销记录。`EditorMove` 继续使用原有无返回值签名。

`EditorSave(st, path) -> int64` 原子写入场景文本，成功时返回原有字符数并清除 dirty 标记，失败时返回 -1 并保留待保存状态。`editor.save` 将写入失败转为工具错误，同批次后续工具仍可运行。

`SceneIo.TryDocFromText(text)`、`SceneIoYaml.TryDocFromYaml(text)` 和 `SceneIoYaml.TryDocFromPathText(path,text)` 返回 `SceneIo.DocRead`。仅当 `ok` 为 true 时使用候选 `doc`。`recognized` 表示有场景标识或有效记录，按路径加载还要求该字段为真。`EditorTryLoad(st, path) -> bool` 在读取失败或场景校验失败时返回 false，保持场景、选择和历史。正负十进制和有限科学计数仍可读。读取并解析成功才替换场景并清空历史。`EditorLoad` 保留调用签名，`editor.load` 将失败转为工具错误。

场景文件的保存和按路径加载都要求实体 ID 为非负整数且唯一。带正号或前导零的等值写法算同一 ID。验证失败时保留之前的文件、编辑状态与选择。合法实体继续按文件顺序加载。

### 4.11 `render/Post.wang`

```wang
pub class PostSettings { bloom_threshold: int64; bloom_strength: float64; bloom_radius: int64; tonemap: bool; vignette: float64; saturation: float64; gamma: float64; }
pub fn post_default() -> PostSettings
pub fn tonemap(img: Image)
pub fn brightness_contrast(img: Image, brightness: int64, contrast: float64)
pub fn saturate(img: Image, amount: float64)
pub fn vignette(img: Image, strength: float64)
pub fn gamma(img: Image, g: float64)
pub fn bloom(img: Image, scratch: Image, threshold: int64, radius: int64, strength: float64)
pub fn box_blur(img: Image, radius: int64)
pub fn post_apply(img: Image, scratch: Image, s: PostSettings)   // bloom -> tonemap -> vignette -> saturation -> gamma
```

`PostComponentsRender(src, scratch, dst, params, stack, presentation_ms) -> VolumeStats` 在 `PostVolume.VolumeRender` 之后按添加顺序合成黑、白和灰度闪屏。输入是明确的呈现毫秒数。采样和渲染保留实例，以便预览反向寻帧。实时调用方可显式调用 `PostComponentStack.RetireBefore(presentation_ms)` 回收已结束的实例。输出使用同一个 `dst`，深度按照原图精确复制。内部 `Image.StoreDepth(index, value: float64)` 保留未绘制像素的 `1.0` 深度值。

### 4.12 `scene/ObjLoader.wang`

```wang
pub fn obj_load_text(text: string) -> scene.Mesh
pub fn obj_load(path: string) -> scene.Mesh

// scene/GltfLoader.wang
pub fn hex_to_bytes(hex: string) -> List<int64>
pub fn f32_at(bytes: List<int64>, off: int64) -> float64
pub fn u16_at(bytes: List<int64>, off: int64) -> int64
pub fn u32_at(bytes: List<int64>, off: int64) -> int64
pub fn gltf_load(json_text: string, bin_hex: string) -> scene.Mesh   // first mesh, first primitive, sparse accessors supported
pub fn gltf_load_glb(glb_hex: string) -> scene.Mesh                 // GLB 2.0 container -> first mesh
```

`v/vn/vt`, `f` with `v`, `v/vt`, `v//vn`, `v/vt/vn`, negative indices, polygon fan triangulation, merged objects, `(v,vt,vn)` vertex dedup.

### 4.13 `game/Tilemap.wang`

```wang
pub fn TilesetNew(tile_w: int64, tile_h: int64) -> Tileset
pub fn TilesetAdd(ts: Tileset, color: int64) -> int64
pub fn TilesetAddRgba(ts: Tileset, w: int64, h: int64, pixels: bytes) -> int64
pub fn TilesetAnimate(ts: Tileset, id: int64, frames: List<int64>, holds: List<int64>) -> bool
pub fn TilesetFrame(ts: Tileset, id: int64, tick: int64) -> int64
pub fn TilesetColor(ts: Tileset, id: int64) -> int64
pub fn LayerNew(name: string, w: int64, h: int64) -> TilemapLayer
pub fn LayerScroll(layer: TilemapLayer, xRate: float64, yRate: float64, repeatX: bool, repeatY: bool) -> bool
pub fn TilemapNew(ts: Tileset) -> Tilemap
pub fn TilemapAddLayer(tm: Tilemap, layer: TilemapLayer) -> int64
pub fn LayerInBounds(layer: TilemapLayer, x: int64, y: int64) -> bool
pub fn LayerSet(layer: TilemapLayer, x: int64, y: int64, id: int64) -> bool
pub fn LayerGet(layer: TilemapLayer, x: int64, y: int64) -> int64
pub fn LayerFill(layer: TilemapLayer, id: int64)
pub fn WorldToCellX(layer: TilemapLayer, ts: Tileset, wx: float64) -> int64
pub fn WorldToCellY(layer: TilemapLayer, ts: Tileset, wy: float64) -> int64
pub fn TilemapDrawView(tm: Tilemap, b: BatchBuilder, view: Rect) -> int64
pub fn TilemapDrawCamera(tm: Tilemap, b: BatchBuilder, view: Rect, port: Rect) -> int64
pub fn TilemapPickCamera(tm: Tilemap, view: Rect, port: Rect, sx: float64, sy: float64, hit: TileHit) -> bool
```

Use the factories to initialize all storage. `Tilemap.tick` selects a frame from the caller's fixed tick. Rendering and picking use the same clipped, rounded edges. `TileHit` reports the source layer, cell coordinates and authored ID of the top visible texel. The two draw functions return submitted quad counts. For a manually assembled `CanvasSystem.batch`, call `BatchPrepare` and `CanvasCompositeGL.Compositor.DrawPrepared(offscreen)` on the owning GL context. See [Tilemap](tilemap.md).

### 4.14 `graphics/GpuScene.wang`

```wang
pub class SceneFrame { ... }      // ok, gpu_px, sw_px, overlap, union, color_match, post_diff, hashes
pub fn scene_frame(sc: scene.Scene, cam: scene.Camera, w: int64, h: int64) -> SceneFrame
```

GPU scene pass (world XYZ + UBO perspective viewProj + albedo palette) and a full-screen tonemap pass, with a clipped software raster / CPU post baseline for comparison. The camera supplies eye, target, up, vertical FOV and near/far; invalid cameras fail explicitly. Vulkan depth range is [0, 1]. The separate depth probe does not provide scene occlusion.

### 4.15 GPU depth / post / UI probes

```wang
// graphics/GpuDepth.wang
pub class DepthFrame { ok: bool; error: string; device_result: int64; rp_result: int64; pipe_result: int64; submit_result: int64; wait_result: int64; width: int64; height: int64; clear_a: int64; far_a: int64; near_a: int64; other_a: int64; clear_b: int64; far_b: int64; near_b: int64; other_b: int64; diff_pixels: int64; depth_clear: int64; }
pub fn depth_probe(width: int64, height: int64) -> DepthFrame

// graphics/GpuPost.wang
pub class PostFrame { ok: bool; error: string; submit_result: int64; wait_result: int64; width: int64; height: int64; gpu_nonblack: int64; cpu_nonblack: int64; avg_diff: float64; max_diff: int64; gpu_img: Image; cpu_img: Image; }
pub fn post_probe(width: int64, height: int64) -> PostFrame

// graphics/GpuUi.wang
pub class UiFrame { ok: bool; error: string; submit_result: int64; wait_result: int64; width: int64; height: int64; quads: int64; batches: int64; gpu_pixels: int64; sw_pixels: int64; match_pixels: int64; mismatch_pixels: int64; gpu_img: Image; sw_img: Image; }
pub fn ui_probe(width: int64, height: int64) -> UiFrame
```

### 4.16 `tools/Asmdef.wang`

```wang
pub class AsmDef { name: string; root: string; references: List<string>; optional_refs: List<string>; define_constraints: List<string>; platforms: List<string>; exclude_platforms: List<string>; allow_unsafe: bool; test_assembly: bool; }
pub class AsmGraph { defs: List<AsmDef>; }
pub class ResolveResult { ok: bool; errors: List<string>; }
pub class ValidateResult { ok: bool; errors: List<string>; }
pub class PruneResult { retained: List<string>; excluded: List<string>; disabled_hits: List<string>; }
pub class AsmStats { total: int64; retained: int64; excluded: int64; disabled: int64; }
pub fn int_text(v: int64) -> string
pub fn def_new(name: string, root: string) -> AsmDef
pub fn def_eq(a: AsmDef, b: AsmDef) -> bool
pub fn def_add_ref(d: AsmDef, name: string)
pub fn def_add_optional_ref(d: AsmDef, name: string)
pub fn def_add_constraint(d: AsmDef, expr: string)
pub fn parse_asmdef(text: string) -> AsmDef
pub fn serialize_asmdef(d: AsmDef) -> string
pub fn graph_new() -> AsmGraph
pub fn find(g: AsmGraph, name: string) -> int64          // -1 when absent
pub fn register(g: AsmGraph, d: AsmDef) -> string        // "" ok
pub fn register_text(g: AsmGraph, text: string) -> string
pub fn def_count(g: AsmGraph) -> int64
pub fn def_at(g: AsmGraph, i: int64) -> AsmDef
pub fn def_names(g: AsmGraph) -> List<string>
pub fn resolve(g: AsmGraph) -> ResolveResult
pub fn platform_matches(d: AsmDef, platform: string) -> bool
pub fn constraints_satisfied(d: AsmDef, defines: List<string>) -> bool
pub fn validate(g: AsmGraph, platform: string, defines: List<string>) -> ValidateResult
pub fn prune(g: AsmGraph, entries: List<string>, disabled: List<string>) -> PruneResult
pub fn prune_stats(g: AsmGraph, res: PruneResult) -> AsmStats
pub fn stats_text(s: AsmStats) -> string
pub fn prune_summary(g: AsmGraph, res: PruneResult) -> string
```

### 4.17 `graphics/GpuShadow.wang`

```wang

```

### 4.18 `render/EngineFrame.wang`

```wang
pub class EngineFrame { ok: bool; error: string; width: int64; height: int64; scene_ok: bool; depth_ok: bool; shadow_ok: bool; post_ok: bool; ui_ok: bool; gpu_pixels: int64; sw_pixels: int64; color_match: int64; depth_diff_pixels: int64; shadow_lit: int64; shadow_occluded: int64; shadow_max_diff: int64; ui_quads: int64; ui_mismatch: int64; final_nonblack: int64; final_hash: int64; final_img: Image; }
pub fn engine_frame(sc: Scene, cam: Camera, w: int64, h: int64, out_path: string) -> EngineFrame
pub fn describe(f: EngineFrame) -> string
```

### 4.19 `render/CameraStack.wang`

```wang
pub class StackEntry { id: int64; name: string; priority: int64; enabled: bool; viewport: Rect; clear: string; clear_color: int64; order: int64; source: Image; has_target: bool; target: Image; scale: bool; shot: Shot; has_shot: bool; }
pub class CameraStack { name: string; entries: List<StackEntry>; }
pub class StackScratch { order: List<int64>; }
pub class PixelRect { x: int64; y: int64; w: int64; h: int64; }
pub class ResolveStats { ok: bool; error: string; total: int64; enabled: int64; drawn: int64; skipped: int64; screen: int64; offscreen: int64; clear_pixels: int64; blit_pixels: int64; frame_hash: int64; order_text: string; }
pub fn stack_new(name: string) -> CameraStack
pub fn stack_scratch_new() -> StackScratch
pub fn viewport_full() -> Rect
pub fn viewport_quad(x: float64, y: float64, w: float64, h: float64) -> Rect
pub fn entry_new(id: int64, name: string, priority: int64, source: Image, vp: Rect, clear: string, clear_color: int64) -> StackEntry
pub fn entry_set_target(e: StackEntry, target: Image)
pub fn entry_clear_target(e: StackEntry)
pub fn entry_from_vcam(v: VirtualCamera, source: Image, vp: Rect, clear: string, clear_color: int64) -> StackEntry
pub fn entry_camera(e: StackEntry) -> Camera
pub fn stack_add(s: CameraStack, e: StackEntry) -> string
pub fn viewport_pixels(r: Rect, w: int64, h: int64) -> PixelRect
pub fn stack_validate(s: CameraStack) -> string
pub fn stack_resolve(scratch: StackScratch, s: CameraStack, main: Image) -> ResolveStats
pub fn stack_describe(st: ResolveStats) -> string
```

### 4.20 `render/PostVolume.wang`

```wang
pub class VolumeParams { brightness: int64; contrast: int64; saturation: int64; vignette_strength: int64; vignette_radius: int64; bloom_threshold: int64; bloom_strength: int64; tonemap: bool; }
pub class VolumeScratch { bright: Image; tmp: Image; }
pub class VolumeStats { ok: bool; error: string; width: int64; height: int64; pixels: int64; nonblack: int64; bright_px: int64; frame_hash: int64; }
pub class CompareStats { pixels: int64; diff_pixels: int64; avg_diff: float64; max_diff: int64; }
pub fn volume_default() -> VolumeParams
pub fn volume_scratch_new(w: int64, h: int64) -> VolumeScratch
pub fn volume_copy(dst: Image, src: Image)
pub fn volume_validate(p: VolumeParams) -> string
pub fn volume_render(src: Image, scratch: VolumeScratch, dst: Image, p: VolumeParams) -> VolumeStats
pub fn volume_to_post(p: VolumeParams) -> PostSettings
pub fn volume_compare(a: Image, b: Image) -> CompareStats
pub fn volume_describe(st: VolumeStats) -> string
```

### 4.21 `runtime/HotReload.wang`

```wang
pub class Sprite { local_id: int64; name: string; x: int64; y: int64; w: int64; h: int64; color: int64; asset: string; visible: bool; }
pub class Prefab { name: string; sprites: List<Sprite>; }
pub class Instance { prefab_name: string; sprites: List<Sprite>; }
pub class AssetEntry { name: string; img: Image; }
pub class StoreSnapshot { version: int64; label: string; prefabs: List<Prefab>; instances: List<Instance>; assets: List<AssetEntry>; }
pub class HotReloadStore { prefabs: List<Prefab>; instances: List<Instance>; assets: List<AssetEntry>; snapshots: List<StoreSnapshot>; version: int64; changes: int64; last_op: string; last_error: string; }
pub class ChangeResult { ok: bool; count: int64; version: int64; error: string; }
pub class RollbackResult { ok: bool; restored_version: int64; restored_label: string; count: int64; error: string; }
pub class RenderStats { pixels: int64; coverage_sum: int64; ops: int64; sprites: int64; }
pub class FrameProof { pixels: int64; coverage: int64; ops: int64; hash: int64; }
pub class ScenarioReport { base: FrameProof; added: FrameProof; edited: FrameProof; swapped: FrameProof; rolled: FrameProof; reg: ChangeResult; ovr: ChangeResult; swp: ChangeResult; rb: RollbackResult; deterministic: bool; }
pub fn store_new() -> HotReloadStore
pub fn prefab_new(name: string) -> Prefab
pub fn prefab_add_solid(p: Prefab, local_id: int64, name: string, x: int64, y: int64, w: int64, h: int64, color: int64)
pub fn prefab_add_textured(p: Prefab, local_id: int64, name: string, x: int64, y: int64, asset: string)
pub fn put_asset(store: HotReloadStore, name: string, img: Image) -> ChangeResult
pub fn register_prefab(store: HotReloadStore, def: Prefab) -> ChangeResult
pub fn apply_override(store: HotReloadStore, inst_index: int64, local_id: int64, field: string, vx: int64, vy: int64, vc: int64) -> ChangeResult
pub fn swap_texture(store: HotReloadStore, name: string, img: Image) -> ChangeResult
pub fn snapshot(store: HotReloadStore, label: string) -> ChangeResult
pub fn rollback(store: HotReloadStore) -> RollbackResult
pub fn render(store: HotReloadStore, img: Image) -> RenderStats
pub fn demo_store() -> HotReloadStore
pub fn run_scenario(verbose: bool) -> ScenarioReport
```

### 4.22 `graphics/RtProbe.wang`

```wang
pub class RtProbeResult { { linked: bool; device_count: int64; extension_found: List<string>; error: string; }
pub fn make_result(linked: bool, device_count: int64, extension_found: List<string>, error: string) -> RtProbeResult {
pub fn no_loader_result() -> RtProbeResult {
pub fn rt_extension_names() -> List<string> {
pub fn project_names(advertised: List<string>) -> List<string> {
pub fn has_extension(result: RtProbeResult, name: string) -> bool {
pub fn probe() -> RtProbeResult {
```

### 4.23 `lib/BeStdlib.wang` (engine facade)

```wang
pub fn MathV3(x: float64, y: float64, z: float64) -> bmath.Vec3 {
pub fn MathV3Add(a: bmath.Vec3, b: bmath.Vec3) -> bmath.Vec3 {
pub fn MathV3Sub(a: bmath.Vec3, b: bmath.Vec3) -> bmath.Vec3 {
pub fn MathV3Scale(a: bmath.Vec3, k: float64) -> bmath.Vec3 {
pub fn MathV3Dot(a: bmath.Vec3, b: bmath.Vec3) -> float64 {
pub fn MathV3Cross(a: bmath.Vec3, b: bmath.Vec3) -> bmath.Vec3 {
pub fn MathV3Len(a: bmath.Vec3) -> float64 {
pub fn MathV3Norm(a: bmath.Vec3) -> bmath.Vec3 {
pub fn MathV3Lerp(a: bmath.Vec3, b: bmath.Vec3, t: float64) -> bmath.Vec3 {
pub fn MathClamp(v: float64, lo: float64, hi: float64) -> float64 {
pub fn MathLerp(a: float64, b: float64, t: float64) -> float64 {
pub fn MathRad(deg: float64) -> float64 {
pub fn MathMat4Identity() -> bmath.Mat4 {
pub fn MathMat4Mul(a: bmath.Mat4, b: bmath.Mat4) -> bmath.Mat4 {
pub fn MathMat4Translate(t: bmath.Vec3) -> bmath.Mat4 {
pub fn MathMat4Scale(s: bmath.Vec3) -> bmath.Mat4 {
pub fn MathMat4Trs(p: bmath.Vec3, r: bmath.Vec3, s: bmath.Vec3) -> bmath.Mat4 {
pub fn MathMat4Perspective(fov: float64, aspect: float64, near: float64, far: float64) -> bmath.Mat4 {
pub fn MathMat4Ortho(l: float64, r: float64, b: float64, t: float64, n: float64, f: float64) -> bmath.Mat4 {
pub fn MathMat4LookAt(eye: bmath.Vec3, target: bmath.Vec3, up: bmath.Vec3) -> bmath.Mat4 {
pub fn MathMat4Point(m: bmath.Mat4, p: bmath.Vec3) -> bmath.Vec4 {
pub fn MathMat4Dir(m: bmath.Mat4, p: bmath.Vec3) -> bmath.Vec3 {
pub fn MathSaturate(v: float64) -> float64 {
pub fn MathSmoothstep(a: float64, b: float64, x: float64) -> float64 {
pub fn MathIClamp(v: int64, lo: int64, hi: int64) -> int64 {
pub fn MathIAbs(v: int64) -> int64 {
pub fn MathIMin(a: int64, b: int64) -> int64 {
pub fn MathIMax(a: int64, b: int64) -> int64 {
pub fn CollSortI64(xs: List<int64>) {
pub fn CollSortString(xs: List<string>) {
pub fn CollUniqueSortedI64(xs: List<int64>, out: List<int64>) {
pub fn CollMapKeysSortedI64(m: Map<int64, int64>, out: List<int64>) {
pub fn CollMapKeysSortedString(m: Map<string, int64>, out: List<string>) {
pub fn CollScaleI64(xs: List<int64>, k: int64, out: List<int64>) {
pub fn CollClampF64(xs: List<float64>, lo: float64, hi: float64, out: List<float64>) {
pub fn CollMapI64ToString(xs: List<int64>, out: List<string>) {
pub fn CollCountAboveI64(xs: List<int64>, threshold: int64) -> int64 {
pub fn FmtI64(v: int64, width: int64, pad: string) -> string {
pub fn FmtHexI64(v: int64, width: int64, pad: string) -> string {
pub fn FmtFixed(v: float64, decimals: int64) -> string {
pub fn FmtFloat(v: float64) -> string {
pub fn FmtPadLeft(s: string, width: int64, pad: string) -> string {
pub fn FmtVec3(v: bmath.Vec3) -> string {
pub fn SerObject() -> json { return Json.Object(); }
pub fn SerArray() -> json { return Json.Array(); }
pub fn SerPutI64(o: json, key: string, v: int64) { Json.Put(o, key, Json.FromI64(v)); }
pub fn SerPutF64(o: json, key: string, v: float64) { Json.Put(o, key, Json.FromF64(v)); }
pub fn SerPutBool(o: json, key: string, v: bool) { Json.Put(o, key, Json.FromBool(v)); }
pub fn SerPutStr(o: json, key: string, v: string) { Json.Put(o, key, Json.FromString(v)); }
pub fn SerPut(o: json, key: string, child: json) { Json.Put(o, key, child); }
pub fn SerPushI64(a: json, v: int64) { Json.Push(a, Json.FromI64(v)); }
pub fn SerPushF64(a: json, v: float64) { Json.Push(a, Json.FromF64(v)); }
pub fn SerPushBool(a: json, v: bool) { Json.Push(a, Json.FromBool(v)); }
pub fn SerPushStr(a: json, v: string) { Json.Push(a, Json.FromString(v)); }
pub fn SerPush(a: json, child: json) { Json.Push(a, child); }
pub class YLine { indent: int64; text: string; } {  }
pub class YParsed { v: json; next: int64; } {  }
pub fn SerParse(text: string) -> json {
pub fn SerGetI64(j: json, path: string) -> int64 { return Json.AsI64(Json.Get(j, path)); }
pub fn SerGetF64(j: json, path: string) -> float64 { return Json.AsF64(Json.Get(j, path)); }
pub fn SerGetBool(j: json, path: string) -> bool { return Json.AsBool(Json.Get(j, path)); }
pub fn SerGetStr(j: json, path: string) -> string { return Json.AsString(Json.Get(j, path)); }
pub fn SerGet(j: json, path: string) -> json { return Json.Get(j, path); }
pub fn SerLen(j: json) -> int64 { return Json.Len(j); }
pub fn SerKeys(j: json) -> [string] { return Json.Keys(j); }
pub fn SerDump(j: json) -> string {
pub fn SerToJson(j: json) -> string { return Json.Stringify(j); }
pub fn SerFromJson(text: string) -> json { return Json.Parse(text); }
pub class Rng { s: int64; } {  }
pub fn RngNew(seed: int64) -> Rng {
pub fn RngNext(r: Rng) -> int64 {
pub fn RngNextFast(r: Rng) -> int64 {
pub fn RngInt(r: Rng, lo: int64, hi: int64) -> int64 {
pub fn RngFloat(r: Rng) -> float64 {
pub class Clock { t: int64; } {  }
pub fn ClockNew(ms: int64) -> Clock {
pub fn ClockNow(c: Clock) -> int64 {
pub fn ClockAdvance(c: Clock, dt_ms: int64) {
pub fn ClockNext(c: Clock, dt_ms: int64) -> Clock {
pub fn LogSetEnabled(level: string, on: bool) -> bool { return Logger.SetEnabled(level, on); }
pub fn LogEnabled(level: string) -> bool { return Logger.Enabled(level); }
pub fn LogDebug(msg: string) { Emit("debug", msg); }
pub fn LogInfo(msg: string) { Emit("info", msg); }
pub fn LogWarn(msg: string) { Emit("warn", msg); }
pub fn LogError(msg: string) { Emit("error", msg); }
pub fn LogSetAppender(kind: string) {
pub fn LogSetFormat(format: string) { Log.SetFormat(format); }
pub fn LogSetClock(ms: int64) { Log.SetClock(ms); }
pub fn LogLevel() -> string { return Log.Level(); }
pub fn LogFields(msg: string, fields: json) { LogInfo(msg + " " + Json.Stringify(fields)); }
pub fn PathJoin(a: string, b: string) -> string {
pub fn PathBase(path: string) -> string {
pub fn PathExt(path: string) -> string {
pub class IdGen { prefix: string; next: int64; } {  }
pub fn IdNew(prefix: string, start: int64) -> IdGen {
pub fn IdNext(g: IdGen) -> string {
pub fn BenchMathOps(n: int64) -> int64 {
pub fn BenchRngOps(r: Rng, n: int64) -> int64 {
```

### 4.24 `render/urp_pipeline`

```wang
pub class UrpAsset { { depth: bool; shadow: bool; tonemap: bool; bloom: bool; vignette: bool; ui: bool; post_volume: bool; width: int64; height: int64; stack: camera_stack.CameraStack; volume: post_volume.VolumeParams; }
pub class UrpScratch { { scene_img: image.Image; composed_img: image.Image; post_img: image.Image; final_img: image.Image; volume_scratch: post_volume.VolumeScratch; stack_scratch: camera_stack.StackScratch; scene_pixels: int64; }
```


### 4.25 `editor/shortcuts`

```wang
pub class KeyChord { { mods: int64; key: string; valid: bool; error: string; }
pub class ShortcutBinding { { chord: string; command_id: string; source: string; }
pub class ShortcutRegistry { { bindings: List<ShortcutBinding>; builtin_count: int64; custom_count: int64; conflicts: int64; }
pub class ShortcutStats { { total: int64; builtin: int64; custom: int64; conflicts: int64; }
pub class DispatchContext { { platform: string; scenes: List<string>; variants: List<string>; output: string; compress: bool; dry_run: bool; }
```


### 4.31 `web/local_storage + web/ws_bridge`

```wang
```


### 4.35 `ui/canvas_system`

- `canvas.RtPreset(key,x,y,dw,dh)` 根据水平 L/C/R/S、垂直 T/C/B/S 以及可选两位轴心生成 RectTransform。S 沿父级拉伸，位置为锚点偏移，尺寸为增量。显式预设在求解后对齐像素。旧的 `RtAnchored` 和 `RtFill` 保留浮点坐标。
- `canvas.DecodePreset(token)` 和 `EncodePreset(key,z)` 在 V2 第十列支持可选的局部深度后缀（如 `CT@-3.5`）。省略时深度为零。旧版读取器不支持带后缀的文件。`CanvasDraft.SetZ(d,z)` 接受 ±4096 以内最多六位小数，PSD 合并单独跟踪深度覆盖。`CanvasSystem.SetZ(id,z)` 更新局部深度，布局时累加到 `CanvasElement.worldZ`。叠加画布的绘制和命中顺序保持不变。
- `CanvasSetZ(sys,id,z)` 返回写入是否成功。`CanvasLocalZ(sys,id)` 返回相对父级的深度，`CanvasWorldZ(sys,id)` 先求解布局再返回画布层级累加值。两种读取在 ID 无效时都返回零。
- BECANVAS2 第九列是稳定 UID，可选第十列是预设。旧行按 LT 解析。新增 `RectTransform`、`RectMask2D`（接受 RectMask）、`Image`、`ModelView`、`ProgressBar` 和 `HealthBar`。第八列存放占位符、工程相对路径或百分比。解码器不读取引用。旧编辑器无法读取新类型或第十列，回退前保留原文件。预制体是单根 V2 画布，实例化后 UID 独立，见[设计器说明](../editor/docs/desktop-review.md#手工拼装-ui-预制体)。
- `CanvasSystem.BindImage(id,picture)` 接受直通 RGBA8。原位编辑字节后调用 `CanvasInvalidateImage(sys,id)`。`BindModel(id,view)` 接受 `ModelView.New(w,h)`。该组件拥有独立场景、相机和深度，修改内容后用 `Invalidate()` 刷新。图层按遮罩裁剪，源采样坐标以未裁剪矩形为准。
- `CanvasPrepare(sys)` 按绘制顺序准备可复用几何。可读 `sys.cached_elements`、`sys.batch.quad_writes`、`quad_reuses` 和累计 `run_rebuilds`。手动变更 RectTransform 后需设 `layout_dirty`。绝对时间发射器独占其粒子池，普通池默认动态更新。
- `CanvasCompositeGL.New(sys,width,height)` 在当前桌面 GL 上下文绑定一个画布。创建 `SpineView` 后调用 `BindSpine(id,stage.target)`。先在同一上下文绘制 Spine 离屏帧，再调用 `Draw(offscreen)`。合成器借用 Spine 颜色纹理，先关闭合成器再关闭 Stage。CPU 和旧 WGL 画布遇到可见 SpineView 显式拒绝渲染。详见[混合验收](ui-validation.md#混合画布与负载验收)。
- `Billboard.BeginMasks(view,first,last)` 开始闭区间排序范围，`SpriteMask(view,img,shape)` 追加世界轮廓，`EndMasks(view)` 结束。消费者的 `interaction` 接受 none、inside、outside。掩码不改写画面或深度。


### 4.45 `graphics/virtual_geometry`

```wang
pub class Cluster { { id: int64; tri_start: int64; tri_count: int64; min_x: int64; min_y: int64; min_z: int64; max_x: int64; max_y: int64; max_z: int64; error: int64; parent: int64; }
pub class VgMesh { { clusters: List<Cluster>; tris: List<int64>; }
pub class VgCamera { { x: int64; y: int64; z: int64; dir_x: int64; dir_y: int64; dir_z: int64; fov: int64; }
pub class VgResult { { ok: bool; error: string; selected: List<int64>; count: int64; tris: int64; hash: int64; }
pub fn QOne() -> int64 { return 65536; }
pub fn MeshNew() -> VgMesh {
pub fn CameraNew(x: int64, y: int64, z: int64, dx: int64, dy: int64, dz: int64) -> VgCamera {
pub fn CameraSetFrustum(cam: VgCamera, tan_half_q16: int64, aspect_q16: int64) -> bool {
pub fn ClusterAdd(m: VgMesh, id: int64, tri_start: int64, tri_count: int64,
pub fn TriAdd(m: VgMesh, x0: int64, y0: int64, x1: int64, y1: int64, x2: int64, y2: int64) {
pub fn Select(m: VgMesh, cam: VgCamera, error_limit: int64) -> VgResult {
pub fn SelectHierarchy(m: VgMesh, cam: VgCamera, error_limit: int64) -> VgResult {
pub fn SelectFrustum(m: VgMesh, cam: VgCamera, error_limit: int64) -> VgResult {
pub fn Render(m: VgMesh, r: VgResult, img: image.Image) -> int64 {
```

### 4.46 `render/dynamic_gi`

```wang
pub class GiProbe { { x: int64; y: int64; r: int64; g: int64; b: int64; source: int64; }
pub class GiWorld { { w: int64; h: int64; bounces: int64; probes: List<GiProbe>; }
pub class GiStats { { ok: bool; error: string; probes: int64; bounces: int64; lit: int64; hash: int64; }
pub fn GiNew(w: int64, h: int64, bounces: int64) -> GiWorld {
pub fn GiSetSource(world: GiWorld, x: int64, y: int64, r: int64, g: int64, b: int64) -> string {
pub fn GiBake(world: GiWorld) -> GiStats {
pub fn GiSample(world: GiWorld, x: int64, y: int64) -> int64 {
pub fn GiApply(img: image.Image, world: GiWorld) -> int64 {
```

### 4.47 `render/sprite_lighting`

```wang
pub class SlSprite { id: int64; x: int64; y: int64; w: int64; h: int64; r: int64; g: int64; b: int64; order: int64; nx: int64; ny: int64; } {  }
pub class SlLight { kind: int64; x: int64; y: int64; dx: int64; dy: int64; range: int64; intensity: int64; r: int64; g: int64; b: int64; } {  }
pub class SlScene { sprites: List<SlSprite>; lights: List<SlLight>; ambient: int64; } {  }
pub class SlStats { ok: bool; error: string; sprites: int64; lights: int64; pixels: int64; lit: int64; hash: int64; } {  }
pub fn SceneNew(ambient: int64) -> SlScene { return new SlScene { sprites: List.New(), lights: List.New(), ambient: ambient }; }
pub fn AddSprite(scene: SlScene, id: int64, x: int64, y: int64, w: int64, h: int64, r: int64, g: int64, b: int64, nx: int64, ny: int64) -> string {
pub fn AddPointLight(scene: SlScene, x: int64, y: int64, range: int64, intensity: int64, r: int64, g: int64, b: int64) -> string {
pub fn AddDirectional(scene: SlScene, dx: int64, dy: int64, intensity: int64, r: int64, g: int64, b: int64) -> string {
pub fn Render(scene: SlScene, img: image.Image) -> SlStats {
```

### 附录 Windows Studio 实验工作台

`src/ui/Flex.wang` 负责整数布局和命中。节点 ID 为正，0 保留给未命中。注册顺序决定层叠顺序，父节点先注册。修改节点属性后重排。坐标与尺寸以客户区像素计，矩形右边和下边不包含在内。

```wang
tree_new(id: int64, axis: string) -> Tree
add(t: Tree, parent_id: int64, id: int64, axis: string, basis: int64, grow: int64) -> bool
node(t: Tree, id: int64) -> Node
absolute(t: Tree, id: int64, x: int64, y: int64, w: int64, h: int64) -> bool
resize(t: Tree, id: int64, basis: int64) -> bool
layout(t: Tree, w: int64, h: int64) -> bool
hit(t: Tree, x: int64, y: int64) -> int64
```

`ui/workspace` 提供 `studio()`、`admin()` 两种 Workspace，分别持有 Tree、Palette 和面板宽高。调用 `arrange(a,w,h)` 或 `drag_split(a,id,x,y)` 得到布尔结果。ID 7、10、13 分别为右、下、左分隔条，后台没有下分隔条。`targets_new() -> Targets` 的 used 在绘制前置零，`bind(t,action,value,x,y,w,h)` 注册可见热区，`target_at(t,x,y) -> Target` 从上向下命中。

`editor/panel` 与 `editor/extensions` 无窗口依赖。控件按绑定顺序绘制及导航。焦点在布局或禁用时校验，事件返回 0 表示未触发。扩展以 owner 批量卸载，命令按注册期 ID 分发，有界队列拒绝溢出。

```wang
panel_new(id: int64, axis: string) -> Panel
bind(p: Panel, id: int64, kind: string, label: string, value: int64, lo: int64, hi: int64) -> bool
control(p: Panel, id: int64) -> Control
layout(p: Panel, w: int64, h: int64) -> bool
pointer(p: Panel, x: int64, y: int64) -> int64
key(p: Panel, k: string) -> int64
slider_x(c: Control) -> int64
set_enabled(p: Panel, id: int64, enabled: bool) -> bool
set_value(p: Panel, id: int64, value: int64) -> bool
set_style(p: Panel, id: int64, ink: int64, background: int64, accent: int64, bold: bool, padding: int64) -> bool
reset_style(p: Panel, id: int64) -> bool
foreground(c: Control, accent: bool, inherited: int64, muted: int64) -> int64

registry_new(capacity: int64) -> Registry
register(r: Registry, owner: int64, id: int64, kind: string, path: string, shortcut: string, target: string) -> bool
unregister(r: Registry, owner: int64) -> int64
find(r: Registry, id: int64) -> Extension
inspector(r: Registry, target: string) -> Extension
trigger(r: Registry, id: int64) -> bool
invoke_menu(r: Registry, path: string) -> bool
invoke_shortcut(r: Registry, shortcut: string) -> bool
rebind(r: Registry, id: int64, shortcut: string) -> bool
set_enabled(r: Registry, id: int64, enabled: bool) -> bool
set_checked(r: Registry, id: int64, checked: bool) -> bool
poll(r: Registry) -> int64
dispatch_next(r: Registry, handler: ExtensionHandler) -> int64
```

`ui/gdi` 的 `surface_new(w,h) -> Surface` 创建 Windows DIB，错误写入 error。box、line、triangle、label 接受 RGB 整数，clip 替换裁切区域，unclip 清除。`present(s,hwnd) -> bool`、`save_png(s,path) -> bool` 共用同一块内存。尺寸变化或退出时调用 `dispose(s)`。

`editor/studio` 的 `studio_new() -> Studio` 返回独立会话。`activate(a,action,value)`、`key(a,k)`、`dispatch(a)` 返回 bool，`refresh(a)` 更新命令可用状态。外部扩展自行消费未处理的队首命令。`editor/studio_view.draw(surface,studio,view)` 与 `editor/scene_view.pick(view,x,y) -> int64` 共享最后一次投影，未命中返回 -1。每个会话只需一份 `scene_view.view_new()`。

`editor/history` 的 HistoryEntry 新增 properties、visible、albedo。通过 `entity_entry(e,selected)` 记录带属性的快照。撤销或重做应用快照时交换前后值。原有 history_entry 和 selection 入口维持变换及选择语义。

`editor/studio_storage` 的 `serialize_layout(a,b) -> string` 与 `restore_layout(text,a,b) -> bool` 持久化两套面板尺寸。场景读写入口为 `store(st,path) -> bool`、`load(st,path) -> bool`，`valid_scene(raw) -> bool` 检查本编辑器规范化文本。详见 [Studio 操作指南](studio.md)。

### Studio 窗口、组件和交互补充

`panel.Control.style` 保存独立 Style。文字、背景和强调色接受 24 位 RGB 或 -1 继承，内边距接受 0 至 65535 或 -1 继承。禁用控件优先使用主题 muted。无效样式不会改变控件。

`editor/dock` 中的 Window 持有一个命令、标题、面板和 WindowHandler。处理器实现 `sync()`、`change(control: int64)`。可保留 EditorState 和 Panel，不得持有宿主形成引用环。扩展注销会将旧命令的 owner 清零并禁用，随后调用 Studio 的 refresh 清理窗口引用。注册示例为 `lighting_window.Lighting` 和 `material_window.Material`，两者均由 `controls() -> panel.Panel` 创建控件树。Lighting 的 `install(r)`、`sync(p,st)` 仍供独立宿主使用。

```wang
dock.dock_new() -> Dock
dock.install(d: Dock, r: Registry, owner: int64, id: int64, title: string, shortcut: string, p: Panel, handler: WindowHandler) -> bool
dock.index(d: Dock, tab: string) -> int64
dock.prune(d: Dock)
dock.input(w: Window, id: int64)
studio.window_input(a: Studio, w: Window, id: int64)
editor.editor_duplicate(st: EditorState) -> int64
editor.editor_toggle_camera(st: EditorState)
editor.sync_entity_camera(st: EditorState, e: Entity)
handles.drag_new() -> Drag
handles.begin(d: Drag, st: EditorState, x: int64, y: int64, scale: float64, cs: float64, sn: float64, pitch: float64) -> bool
handles.segment(d: Drag, axis: int64, ax: int64, ay: int64, bx: int64, by: int64)
scene_view.start_drag(v: View, st: EditorState, d: Drag, x: int64, y: int64, axes_only: bool) -> bool
handles.preview(d: Drag, st: EditorState, x: int64, y: int64)
handles.finish(d: Drag, st: EditorState, accept: bool) -> bool
```

按下时以视口上次绘制的世界轴线段启动拖动，轴号 1、2、3 对应 X、Y、Z。预览总是相对于开始值，结束时仅对已提交的变动写入历史。HistoryEntry 的 structural 为 entity 或 camera 时保留原列表位置，detached 和 camera 仅在对象移除后持有对象。复制返回新 ID，无选中实体时返回 -1。

Studio 场景兼容 v1，末尾可按注册顺序追加 `component ` 和 CameraComponent.to_data()，每项一行。旧场景不包含这些行，仍按原字节序列化。未知组件、重复相机、孤立实体或非规范记录均拒绝读写。独立的 scene_io 文本接口只读写场景本体。
### 4.48 玩家场景、参考帧与 GPU 数据（player_scene / player / player_geometry）

```wang
// src/PlayerScene.wang
pub fn build_behavior() -> List<float64>
pub fn build_scene() -> scene.Scene
pub fn build_camera() -> scene.Camera
pub fn render_frame(sc: scene.Scene, cam: scene.Camera, img: image.Image, tick: int64, color: int64) -> void

// src/Player.wang
pub class Surface { world: scene.Scene; camera: scene.Camera; frame: image.Image; }
pub fn player_open() -> Surface
pub fn player_draw(surface: Surface, tick: int64, color: int64) -> List<int64>
pub fn player_frame(tick: int64, color: int64) -> List<int64>

// src/PlayerGeometry.wang
pub fn material_code(layer: int64, spin: bool, tint: bool) -> int64
pub fn player_geometry() -> List<float64>
pub fn scene_geometry(sc: scene.Scene, cam: scene.Camera) -> List<float64>
pub fn scene_stream(sc: scene.Scene, cam: scene.Camera, behavior: List<float64>) -> List<float64>
pub fn player_step(cursor: int64, ticks: int64, event: int64, after: int64, next: int64, primary: int64, secondary: int64, speed: int64) -> int64
pub fn player_yaw(ms: int64) -> float64
```

- 软件参考：`player_open` 预分配场景、相机和 320×180 帧；`player_draw` 返回同一块 RGB（320×180×3），下帧覆盖。仅单帧参考用 `player_frame`。
- `be.scene/1` 几何节点[移除材质](material-layers.md#移除材质)时显式写 `"material":false`，不得含 rgb、layer、spin、tint。此时 ID 1 也按白色、0 层、不自转、不染色烘焙；无标记时沿用原规则。标记不进入 BE2。
- GPU：`player_geometry` 为默认场景入口；`scene_geometry` 展开可见三角形。宿主上传时收窄到 float32。前 21 个值为列主序、单位宽高比 GL VP 矩阵（16），归一化入射方向（3）、强度和环境光。顶点步长 11：世界坐标 xyz、世界法线 xyz、RGB 整数值（0xRRGGBB，不是位转换）、旋转中心 xyz、材质码。材质码 0 表示无图不旋转不染色，1 表示第 1 层、旋转、可染色；其余组合由 `256 + 4*layer + (spin?1:0) + (tint?2:0)` 编码。静态节点仅接受 0、1、256..515 中的整数，同一三角形必须一致。非零 actor 见 §4.55。
- BE2 资源为小端 float32，共 21 + B + 33 × N 个值，B 为 0 或 99，实际三角形数 N 为 1..(65536 − B/33)，总长不超过 8650836 字节。
- BEM3 为 BE2 的 32 位分块后继：24 字节头（magic `BEM3`、u32 version=1、u32 flags bit0=behavior、u32 chunkCount、u32 triangleCount、u32 reserved=0），随后 21 个头 f32 与可选 99 个行为 f32；每个分块为 u32 triangleCount + triangleCount × 33 f32。N 为 1..1048576，分块数 1..65536，每块 1..65536 个三角形，总长不超过 138674680 字节；解码后与 BE2 的 uniform/behavior/triangle 布局逐位一致。零基下标 21 为 `-16777216` 时，21..119 为行为表，VBO 从第 480 字节开始；无表则从第 84 字节开始。除标记外各值有限且绝对值不超过 16777215。签名、通道、版本与哈希见 [发布契约](players.md)。
- `scene_geometry` 不附行为表；`scene_stream` 只接受经验证的 0 或 99 个表值。游标 `((id * 65536) + age) * 360 + phase`。`player_step` 在首个到期点停止，返回 `新游标 * 256 + 剩余 tick`。事件 1/2 不同时推进时钟，纯计时以 0..240 tick、事件 0 传入。接收方重新查行直至余量为零。迁移与参数界限见[行为契约](player-behavior.md)。
- 无行为表时，`player_yaw` 按 60 Hz 每 tick 1°、6000 ms 周期返回弧度，仅用于显示；替换场景不重置时钟。

### 4.49 BE3 细节贴图（BTX1 / BTX2）

`texture.txt` 按 BE3 独立验签，指向 `<sha256>.betex`。二进制从偏移 0 起为四字节 ASCII `BTX1`、小端 uint32 宽高各一个、从上到下紧密排列的 RGBA8 UNORM（直通 Alpha）。宽和高各 1..2048；严格等于 12 + 4×宽×高 字节，不接受填充或尾随内容。

数组头为 `BTX2` + 小端 uint16 宽、uint16 高、uint32 层数（2..64）。宽高各 1..2048，合计不超过 4194304 个像素，随后为各层顺序紧密排列的 RGBA8；不接受填充或尾随字节。BE2 要求的最高层不能超过数组深度；高于 1 时走 BE4 整组热更。详见[材质层](material-layers.md)。

仅在 `layer > 0` 时采样 GPU 数组的 `layer-1`。用旋转前的世界坐标减去旋转中心；按旋转前法线绝对值最大分量选 X→zy、Y→xz、Z→xy，并列优先 X 再 Y。每世界单位平铺一次，线性过滤，首行 v=0。最终 RGB 为受光颜色乘以 `mix(白色, 采样RGB, 采样Alpha)`。无内置图时用白色，签名热更覆盖内置图，不能修改 BE1、BE2、动画时钟或未绑定贴图的节点。上传在初始化与资源切换时发生。

### 4.50 BE4 整组更新

具名目录 BPK2 使用 asset-graph 协议。共用 BE4 根签名，覆盖所有节点，最多 512 个节点、目录 256 KiB；BPK1 上限仍为 8192 字节。客户端校验整图，只组装所选包，传给渲染器的顺序仍是 BE1/BE2/BE3/可选 BE5，BEP2 没有改变。`tools/player.ps1 -Graph <json> [-AssetGroup <id>]` 选择内置组；Android、Web、iOS 加 `-Bundle` 时同一显式选择器传入更新器。Windows 更新选择器在 `update-bundle.ps1` 指定。空选择器跟随签名默认组，显式选择不回退。

BE4 发布端和各宿主共用 签名索引、目录、分块 ABI；用法与复验见 [整组热更](bundles.md)。`bundle.txt` 是唯一可变的远程入口。签名绑定目录摘要，目录绑定 BE1/2/3 依赖顺序、精确字节数和分块摘要。每种资源单独按 262144 字节切块。只有同一代全部资源验证成功才切换显示；原生和 Web 均不从下载内容装载代码。

Windows 更新器另派生本地 `active.bepack`：ASCII BEP2、版本/场景长度/贴图长度/音频长度四个小端 uint32、RGB 三字节和一个零字节、场景、贴图、音频，最后附前面所有字节的 SHA256 原始 32 字节。目录第 5 行可选 BE5；缺省时音频长度为 0，使用内置音频。校验摘要不替代对网络签名的验证；该派生文件只在本机可信缓存中使用。

### 4.51 BE5 提示音及 Wang DSP 换片

播放器 `audio.txt` 指向 `<sha256>.beaudio`。BAK1 为 48 kHz 双声道 PCM16LE，见 布局及限制。独立 Wang DSP 的 `pub fn AudioReplaceClip(s: AudioSystem, id: int64, sample_rate: int64, pcm: List<int64>) -> int64` 与 AudioLoadClip 同样拷贝并钳位单声道样本，仅能在混音调用之间替换已注册 ID；成功返回 ID，不存在/空样本/非法采样率返回 -1，不变更旧片。AudioSource.pcm 引用播放时的样本，停止时归还为 AudioSystem.silence 空列表。采样率元数据不触发重采样。

### 4.52 PSD 图层预制体（src/editor/PsdPrefab.wang）

`Layer` 包含 id/parent/x/y/width/height/opacity:int64、name/asset:string、group/visible/effective_visible:bool。`Document` 包含 width/height:int64、layers:List<Layer>、prefab:pref.Prefab、error:string。公开 `parse(text:string, asset_root:string) -> Document`、`load(folder:string) -> Document`；先检查 error。构建期 `tools/import-psd.ps1 -Psd <file> -OutDir <dir>` 生成 prefab.bepsd 与 layers/<sha256>.png。详见 [PSD](psd.md)。

### 4.53 Inspector 扩展（src/editor/InspectorLibrary.wang）

`ValueRule.validate(value:string) -> string` 以空串表示通过。公开类型 Field、Inspector、Picker；以下 i:Inspector，p:Picker，未注类型的输入均为 string。

- `inspector_new() -> Inspector`；`field_new(id,label,kind,initial)`、`number_field(id,label,kind,initial,minimum:float64,maximum:float64)`、`button_field(id,label,action)` 返回 Field。
- `inspector_allow(i,action)`、`inspector_add(i,f:Field)`、`inspector_visible(i,id)`、`inspector_enabled(i,id)`、`inspector_write(i,id,value)` 返回 bool。读取、动作和校验 `inspector_read(i,id)`、`inspector_action(i,id)`、`inspector_validate(i,id,value)` 返回 string。
- `picker_new(x,y,w,h,row_height:float64) -> Picker`（参数均 float64）；`picker_add(p,id,label,keywords)`、`picker_select(p,id)` 返回 bool。`picker_filter(p,query)`、`picker_count(p)` 返回 int64；`picker_scroll(p,offset:float64)` 不返回值。`picker_id(p,index:int64)`、`picker_label(p,index:int64)` 返回 string。p.selected:string，p.list:virtual_list.VirtualList。详见 [扩展用法](inspector-library.md)。

### 4.54 静态 GLB 与 Player 内置几何

- `be.scene/1` 节点的 `mesh` 除原图元外可给相对场景目录的本地 .glb，`meshIndex` 仅限模型，整数 0..4095，省略为 0。选取局部网格所有三角图元，不应用源节点层级、蒙皮或 PBR。具体布局和上限见[导入契约](static-models.md)。
- `tools/read-scene.ps1 -InspectModels` 输出 JSON 数组，每项仅 id、name、mesh、meshIndex。该脚本和 `tools/cook-scene.ps1` 接受 `-Dependencies ([ref]$deps)` 返回本地模型路径列表；后者 `-Tint RRGGBB` 仅覆盖启用 tint 的节点。图缓存键包含模型内容摘要。`tools/templates.ps1 -Action Create -ScenePreset behavior|models` 默认 behavior。
- `tools/player.ps1` 对含模型场景自动烘焙。底层 `tools/windows/build.ps1`、`tools/pack-apk.wang.ps1`、`tools/pack-web.ps1`、`tools/pack-ios.ps1` 可传 `-BaseScene <BE2 文件>`，分别写入 PE RCDATA 303、assets/base.bemesh、base.bemesh、Player/default.bemesh。显式指定时不能用图元静默兜底。iOS 新增 `int32_t BEPrepare(void)` 初始化 Wang AOT（1 成功、0 失败）；模型路径不调用旧的 BEGeometry 生成几何。不更改 BE2 顶点格式、行为表、BE4 签名或更新顺序。

### 4.55 项目游戏 / BE2 actor

- 对外入口 `tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -Project <新目录>`。新工程元数据额外记录 `gameplay: "src/gameplay.wang"`。脚本 `tools/player.ps1 <target> -Project <工程>` 不与 Graph、Scene、Audio、Texture 合用。底层四个打包器的 `-Game` 要求预烘焙 BaseScene 和临时项目入口。Live 用 `tools/live-graph.ps1 -Project <工程> -Launch`，与 Graph 和 Player 互斥。Windows 内部 PreviewOnly 仅在新会话 native/ 下生成 LivePlayer.exe，不能安装。
- 节点及 scene.Entity 新增 `actor: int64`（源 JSON 省略为 0），整数范围 0..16。新函数 `player_geometry.actor_code(actor:int64, layer:int64, spin:bool, tint:bool) -> int64`。原始码为 actor × 1024 + 材质码；actor=0 保留旧编码，非零只允许余数 256..515，不得用 0/1 的旧捷径。三角形的完整原始码须一致。层数取余数解码。顶点步长、BE2/BE4 签名不变。旧版严格读取器拒绝含 actor 的新资源，不能给旧二进制投放。只读查询 `tools/read-scene.ps1 <scene> -InspectActors` 返回非静态 id/name/actor。
- 项目提供 `pub class Session`、`pub fn start(speed:int64) -> Session`、`pub fn frame(session:Session, ticks:int64, keys:int64) -> List<float64>`，返回 68 个有限值，绝对值 ≤16,777,215。每个引擎实例持一个状态，0 步只读，1..8 步，每步 1/60 秒，速度为内部步数倍率。输入位掩码：1/2 左右、4/8 前后、16/32 Q/E、64 拾取、128 重开。游戏沿用原始 Demo3D 的浮点 step，不是引擎定点物理。
- 临时 AOT 桥：初始化 Wang 后调用 `void* BEGameCreate(void)`；`int32_t BEGameFrame(void*, int32_t ticks, int32_t buttons, float* out68)`，1 成功，0 失败；销毁 `void BEGameDestroy(void*)`。iOS 另有 `int32_t BEGameEnabled(void)`。第 0 个 vec4 是镜头偏航（弧度）、得分、闪光、目标数；第 1..16 个 vec4 是世界偏移 XYZ、局部偏航（弧度，100 为隐藏）。先绕节点中心旋转再位移，镜头绕原点旋转，不旋转光源。无项目逻辑时各槽零变换。热更不销毁状态。详见[项目实战](project-gameplay.md)。

### 4.56 项目游戏 / GPU 精灵

- 对外入口 `tools/templates.ps1 -Action Create -Id demo2d -ScenePreset gameplay -Project <新目录>`。与 4.55 同样的元数据和 -Project 操作。默认输出按 4.57 分项目隔离；底层四个打包器传 `-Game -Sprites`，不通过场景内容猜测渲染模式。图中的 BE2 必须通过校验，但不绘制。
- 项目除 4.55 的 start 和 frame 外另提供 `pub fn sprites(session: Session, width: int64, height: int64) -> List<float64>`。在 AOT 的游戏翻译单元中定义 BE_PROJECT_SPRITES 和 `int32_t BEGameSprites(void*, int32_t width, int32_t height, float* out8192)`，iOS 通过 BESpritesEnabled() 查询。尺寸 1..65536。成功返回实例数 1..1024，失败 -1 且不写入。每实例为中心 x/y、宽、高、图块编号、RGB24、透明度、顺时针弧度共八个 float。位置尺寸以绘制目标宽高分别归一化，左上原点，宽为负时翻转 U，高必须正，中心旋转在像素空间进行。整数编号 0..255，RGB 0..16777215，透明度 0..1。按提交顺序混合，非预乘透明度。
- 输入位 1/2/4/8 左右上下，16/32/64 三项升级，128 重开。2D 的 BEGameFrame 输出 68 floats，下标 0..18 是步数、分数、状态（0 游戏、1 选卡、2 结束）、等级、x、HP、y、最大 HP、击杀、经验、升级阈值、敌人数、弹数、掉落数、护盾、选项数和三个升级 ID。模板其余值为零。
- 纹理必须是 512×512 单层 BTX1，按每行 16 格划分 32×32 像素图块。更新器 `tools/update-bundle.ps1 -Sprites` 和 `tools/update-player.ps1 -Texture -Sprites` 在提交前验证；2D Windows 分发副本默认开启。详见[实战和复验](sprite-gameplay.md)。

### 4.57 独立游戏身份与交付核对

- `tools/templates.ps1 -Action Create` 新增可选 `-ApplicationId`，未指定则生成随机 ID，写入新工程根目录的 player.settings.json。既有工程只通过 `tools/player-identity.ps1 -Project <目录> -Initialize [-ApplicationId <id>]` 初始化；无覆盖、无静默补值。文件格式 be.player/1，字段、边界和实例见[项目身份](project-identity.md)。同一应用在不同路径构建仍使用同一身份。
- `tools/player-identity.ps1 -Project <目录>` 返回 applicationId、version、build 和来自 game.settings.json 的 title；传 `-Identity <字典>` 复核四字段。统一入口对项目传递 -Identity 给 Windows/iOS/Web，对 Android 传递 Package、VersionName、VersionCode、Label。项目默认输出 dist/projects/<applicationId>/<target>/，显式 -OutDir 不变。独立场景不使用项目身份。Live 仍由会话隔离。
- `tools/templates.ps1 -Action Info -Project <目录>` 返回单行 be.project-info/1：template、presentation、player、resolution、speed、palette、group、assets、output。只读项目元数据与图，不编译。be-cli 的 project 子命令透传 templates 参数。
- `tools/verify-project-build.ps1 -Project <目录> [-AssetGroup <组>] [-Installed] [-MuMu]`（be-cli verify-project）核对四份平台交付物，成功输出 be.project-verification/1。-Installed 核对 Windows 安装，-MuMu 冷启已安装 APK。单项资源核对用 verify-player-texture.ps1 的 -Project 与 -Summary。iOS 归档脚本还须核对已签名 Info.plist；导出包附 player-identity.json 在 Player/ 外，不作为游戏资源。

### 4.58 按应用签名的热更新

- 项目 BE1..BE5 签名输入为 ASCII `BEP1:<applicationId>:BE<n>:<version>:<sha256>`，无 BOM、空格或换行。P-256 / SHA-256，64 字节 P1363 转标准带填充 Base64。线格式仍为 `BE<n>:<version>:<sha256>:<signature>`（≤192 字节），版本为 1..2147483647 无前导零，哈希为 64 个小写十六进制字符。项目禁止回退无域；仅独立引擎示例省去 BEP1:<applicationId>:。旧版未绑定记录不进入项目缓存。
- publish-bundle.ps1 的 -Project 自动取本地 ID 和图，不能同时传 -Graph 或 -ApplicationId。其余发布模式及 publish-player.ps1、update-player.ps1、update-bundle.ps1 新增 -ApplicationId；可信输入校验使用 player-identity.ps1 -ApplicationId。Windows 项目安装副本固化 ID，拒绝不同覆盖。Live 的签发、验收使用同一项目 ID。应用 ID 不影响目录、块或资源的内容摘要。见[签发、迁移、验证](project-signed-updates.md)。

### 4.59 GPU 工程热更设置 / BPK3

- 仅在工程缺少 `assets/particles.json` 时，项目发布器选择本节的 BPK3。显式配置（包括停用）使用 4.69 的 BPK4，仍遵循本节速度、选组和签名约定。
- publish-bundle.ps1 -Project 读取 game.settings.json；palette=0 选图默认组，1 选 night。目录首行 ASCII `BPK3:<rollout>:<defaultGroup>:<speed>`，速度只允许单字节 1..4。仅接受绑定项目身份的签名，其他行、容量、拓扑、选择器和分块沿用 BPK2。测试最终 .dev 包名可传 -Graph -ApplicationId <id> -GameSpeed <n>，默认 -Graph 无速度仍产出 BPK2。-AssetGroup 显式指定时优先；启动包内置配色不隐式固定远端组。
- Windows 派生包 BEP3 沿用 BEP2 的长度、摘要和偏移；魔数改为 BEP3，字节 23 存 1..4 的整数。BPK1/BPK2 对应 BEP2，字节 23 必须为 0。不能把缺省倍率当作维持上版的动态值。
- 工程 gameplay.Session 须有 `speed: int64;`。新 C ABI `int32_t BEGameSpeed(void* game, int32_t speed)`：同渲染线程提交，1..4 覆盖、0 恢复编译值，返回 1 成功；空句柄、非法值、失败返回 0。不推进帧、不重建游戏。Live 项目本地验证且提交后输出 `committed=<资源版本> elapsedMs=<耗时> speed=<倍率> group=<有效组>`；不代表已呈现。详见[操作和证据](live-game-settings.md)。

### 4.60 可信开发会话 / BES1

- [Android 离线对照](android-code-preview.md)限定 `android -PreviewOnly -Project A -CompareProject B`。旧版固定链接第二份原生玩法，当前 Embed 宿主在双会话接入前拒绝该入口。旧版 JNI 切换返回 0（A）、1（B）、-1（拒绝，原模块继续）；不跨库释放对象。仅预览生成 be.android-comparison/1，字段 package、project、template、schema、sourceA、sourceB、sha256。正常玩家不暴露该 JNI 或备用库。

- [implemented] 依赖摘要：`tools/reload-schema.ps1 -Source <src> -PackageRoot <工程根>`；隔离副本改传 `<stage>/src/project`、`<stage>`。两处及发布前的 `-DigestOnly` 使用同一个 `stage-framework.ps1 -Project <根> -Snapshot` 只读校验。项目与框架分别解析相对导入，只有项目可以通过别名 fw 引用已安装副本。未声明则保留原摘要；已声明则追加包版本及按序排列的框架文件。方法内容参与 digest，版本、文件集合、类与导入参与 schema。开发者仍须保证状态不含外部句柄。见[复验](native-gameplay-reload.md)。
- 仅 Windows `live-graph.ps1 -Project P -Launch -WatchCode` 自动监听。普通 Live 和安装包无加载器。Windows 私有目录下 `source.json` 锁定初始 schema、digest、applicationId、sprites、speed。每代只写 game-N.dll，再原子发布 ASCII `code.ready`：`BEC1:N:<DLL小写SHA256>`，回执 `code.status` 为 `accepted:N` 或 `rejected:N`。正向代号，单写者。同一帧线程迁移、试帧、切换；对象只能由所属模块释放。DLL 另导出 int32_t BEGameInit(void)，初始化成功返回 1。
- 上述组合专用的 `-EditorPlay` 由 Editor 在信任确认后调用。会话追加 `editorPlay:true`；隐藏启动 LivePlayer.exe 后独占一行 `editor-play-pid=<十进制PID>`，不是窗口就绪或可信身份证明。Editor 复核作业、PID 和窗口归属后停靠并显示；暂停、步进、性能沿用单人 P1 接口。只在此模式下，候选额外导出与 BEGameSnapshot 同签名的 BEGameProfileSnapshot，由当前模块按 §4.63 源码摘要写存档，不得用布局摘要替代。
- 仅开发版 ABI：`int32_t BEGameSnapshot(void* game, unsigned char* out, int32_t capacity)`，空缓冲和 0 查询长度，写入返回实际字节数，失败 0；`void* BEGameRestore(const unsigned char* bytes, int32_t size)` 成功返回新句柄，失败 nullptr。BES1 + 2/3 模式字节 + 64 字节布局摘要 ASCII + 有界对象图 + 小端 FNV-1a32，最大 4 MiB。仅本次开发会话使用，不是存档或安全认证。
- Web 手选本地候选，不用 BEC1 文件监听。与 BEP1 资源签名无关。完整边界及复验见[本地代码热更](native-gameplay-reload.md)。

### 4.61 开发帧采样 / be.frame/1

- 测量文件只在 build 下生成，不进入安装包或 BE4。每游戏记录 platform、template、applicationId、renderer、width、height、warmup、frames、durationMs、timing、samplesMs、memoryKind、memoryBytes、evidence；format 固定 be.frame/1。时间为毫秒，帧数等于去预热后正有限采样数，内存是字节数而非 MiB。evidence 必须是同目录单个非空画面 PNG，尺寸与可绘制区相符。
- `node tools/frame-budget.mjs [--matrix] [--hz 60] [--max-p95-ms N] [--max-growth-mib N] [--max-long-frames N] <报告...>` 输出 be.frame-summary/1。退出 0 表示成功测量或满足明确给定的限制，1 无效证据，2 超过指定门槛。--matrix 必须是 Windows、Android、Web 各两游戏，校验编译器一致、项目活动、Android 安装包摘要与独立截图。详见[帧预算](frame-budget.md)。

### 4.62 Android App Bundle

- `tools/player.ps1 android -AppBundle [-Bundletool <jar>]` 与底层 pack-apk.wang.ps1 同名参数选择 AAB，独立于 BE4 的 -Bundle，默认 APK 不变。拒绝 -VerifyInstall、帧探针与离线开发源。输出 blackengine-game.aab；签名、身份、原生 ABI、对齐配置和内容验证均通过后才替换目标。
- `tools/verify-project-build.ps1 -Project P -AppBundle [-SignerSha256 <hex>]` 扩展 be.project-verification/1，附加 sha256.aab 与 aabSignerSha256；verify-player-texture.ps1 -AppBundle 增加一份 base/assets 对照。MuMu 常规 APK 核对与 AAB 安装测试分离。verify-mumu.ps1 -Installed -Apk <base> -SplitApks <配置包路径数组> 校验全部设备端摘要并返回 installedSplitSha256；完整流程见[Android 分包](android-app-bundle.md)。

### 4.63 可选本地账号与 BEPF1

- 普通 Windows 原生工程 Player：`--player-id p1|p2 --profile-root <existing-local-dir>`。同根按应用 ID、账号分区。Game.profiles = ASCII `BEPROFILES1:<SHA256小写>:<applicationId>`，无 BOM/换行。档案含 state.bin、player.json 和独立缓存；锁定期间同账号不能重复写。详见[Windows Player](windows-player.md)。
- BEPF1 持久化外层绑定应用、账号、修订、相位和 SHA256；内部复用 4.60 的有界对象编码，但只接受完全相同的项目源码摘要，不接受开发期迁移数据，也不启用 DLL 加载器。非安全认证。
- Editor Play 使用原用户目录下 BlackEngine/EditorPlayers 的 P1 账号锁与 BEPF1，存档仍要求源码完全一致。仅该预览保留进程级 LOCALAPPDATA 指向随机会话，资源只轮询私有 BlackEngine/Player，不使用账号的 BEP1。禁止 P2 和联机参数。

### 4.64 确定性粒子 VFX1

- `src/particles/Vfx.wang` 与包 `packages/vfx`：`VfxNew(capacity,seed)`、`VfxSubmit(h,tick,seq,x,y,z,count,life,rgb)`、`VfxStep(h,ticks)`、`VfxHash(h)`、`VfxSnapshot(h)`、`VfxRestore(h,data)`、`VfxCanvas(h,enabled)`、`VfxDraw(h,alpha)`。整数步进，坐标与插值比例千分之一；默认 3D，Canvas 不进入模拟。VFX1 快照为有界 List<int64>，绘制为每粒子 7 × float64，详见[协议与边界](vfx.md)。

### 4.65 GPU 工程手柄输入

键盘另用 [be.keyboard/1](player-keyboard.md)，在项目根读取 keyboard.settings.json。Windows、Android、WebGPU 编译 50 个整数，不更改 Wang frame 或手柄协议。R 与 2D 升级只在按下沿生效；Windows 与 Web 代码重载必须匹配本次构建的有效按键表。

- 工程根可选 `gamepad.settings.json`，格式 `be.gamepad/1`。18 个槽按 [映射表](player-gamepads.md#按工程改键) 顺序编码为 0…127 的动作掩码，重置仍为 128 组合键。仅在构建阶段生成宿主常量，不能把它当作可热更资产或存档偏好。默认表与校验入口为 `tools/gamepad-map.ps1`。

- 沿用 `frame(session, ticks, keys)` 的 8 位掩码，不增加设备 ABI。手柄和已有输入按位或，已释放的短按只交给下一批的第一步。位值、摇杆阈值、边沿及各平台实测范围见[手柄输入](player-gamepads.md)。

### 4.66 Windows 本机联机双开 [partial]

- 联机调试使用配套的 Editor、原生玩家和手动开启的回环服务。P1 可在当前已确认 tick（含 0）发 `{"op":"hold","tick":N}`，服务将同一确认发给两席；不推进 tick、不清除已投递的 P2 输入。拒绝非 P1、错序、P1 已投票、额外字段或重复键。只有成功送达双方的 hold 才同时续期；无效请求不续期。
- 嵌入窗口调试命令与回执见 [player-transport](player-transport.md)。只有两边都确认同一 tick 才可标记为共同暂停。诊断比较该时刻的 68 项姿态字节及可选粒子哈希；不能据此推断全世界状态、图像或网络预测一致。

- 在 4.63 的普通账号参数后显式追加 `--sync frame|state --room NAME [--port N]`，才启用本机 WebSocket。两席必须同版本、同构建、同房间。新局不恢复/写入 BEPF1，不应用各自缓存，不允许单侧暂停、步进或恢复会话。见[原生回放与协议](test-sync.md)。
- `frame` 每席传 8 位输入。默认按位或；项目可选实现 `src/Duo.wang` 的 `pub fn frame(session: gameplay.Session, tick: int64, p1: int64, p2: int64) -> List<float64>`，每组已确认输入各调用一次，tick 从 1 递增。返回约束同 project_frame。无隐式本地席位、网络对象或序列化的内存地址。3D `state` 用 69 个 int32 传阶段和姿态，不传完整模拟世界。

### 4.67 Windows gameplay 周期发射器 [partial]

- 可选 `assets/particles.json`，格式 `blackengine.particles/1`，全字段约束见 [打包与验证](player-particles.md)。默认 3D 世界 / 显式 Canvas；2D 必须 Canvas。仅有效且启用时将参数和 Wang 模拟编入 Player，D3D12 增加 shader 资源 307/308。游戏 DLL、存档和网络状态不包含发射器。
- 单实例容量 4096，每次 0–32 逻辑步。新局或存档续玩时表现时钟从零开始；暂停、重绘、设备恢复和代码替换不推进时钟。VFX1 哈希不含投影空间。联机诊断 `sync-vfx` 在原姿态日志之外记录表现时钟与哈希，不改变网络包格式。

### 4.68 原生移动端与 WebGPU 的粒子批次 [partial]

- 引擎 `packages/player-emitter` 使用 `src/particles/PlayerEmitter.wang`。Windows、Android、iOS 导出和 WebGPU gameplay 从同一份 `assets/particles.json` 编译；未启用时不引入模拟和实例资源。Web 专用 Emscripten 模块与移动端的原生库不混用。协议测试见 [各端粒子验收](player-particles.md)。
- 移动端及 Web 共用生成的 C ABI：`BEParticlesMode` 返回 1 世界、2 Canvas；`Create/Destroy` 的句柄归单个游戏实例，非 GPU 上下文。`BEParticlesAdvance(fx,ticks,buttons,speed,frame)` 仅在玩法采样成功后调用；ticks=0..8，speed=0 恢复编译值，1..4 为倍率，frame=poses[0]（2D 取实际消费帧差）。返回 1 成功，0 失败。
- `BEParticlesDraw(fx,vp16,width,height,yaw,out32768)` 读取列主序矩阵，输出 0..4096 个实例，失败 −1；实例为 8 个 float：[clip X,Y,Z,W，裁剪空间半宽、半高，RGB24，alpha]。Z 范围为 −W..W，Metal 与 WebGPU 转到 0..W。`BEParticlesTick/Hash` 仅作诊断，不用于反推模拟。iOS 目前仅完成源码和宿主桥接验证。

### 4.69 项目粒子设置 / BPK4 [partial]

- 仅限 BEP1 项目域。BE4 目录首行为 `BPK4:<rollout>:<defaultGroup>:<speed>:<enabled>:<canvas>:<seed>:<count>:<life>:<interval>:<x>:<y>:<z>:<rgb>`。末十项为规范十进制 int32，布尔值 0/1，RGB24 为 0..16777215；其余边界与[源文件](player-particles.md)一致，拒绝前导零、`+`、`-0`、漏项和越界。2D 必须 Canvas。无编译支持时只可接受停用设置。Live 提交日志在 4.59 后追加 `particles=<0|1> canvas=<0|1>`。收到旧目录按二进制内置值恢复，不沿用上次粒子覆盖。
- Windows `active.bepack` 魔数 BEP4；字节 4..23 同 BEP3，24..63 顺序存十个小端 int32，载荷从偏移 64 开始，末尾为此前全部字节的 SHA-256。仅为本地派生文件，不能替代网络验签。
- 编入粒子的移动端 / Web gameplay C ABI：`void *BEParticlesCandidate(void *fx, const int32_t *ten)` 借用有效句柄，`ten` 指向上述十项，传 NULL 表示烘焙值。失败返回 NULL；配置等效返回原指针；变化返回新句柄，时钟清零，继承 2D 上次消费帧。`int32_t BEParticlesSpace(void *fx)` 返回 −1 失败、0 停用、1 世界、2 Canvas；`BEParticlesMode()` 仍为编译时默认空间。停用时合法 Advance 成功、Draw 返回 0。
- 提交由渲染线程串行完成。仅当候选非空且不同于原句柄时，失败释放候选，成功接管候选并释放旧值。若 2D 异步提交期间原会话继续推进，须在每次采样后以 0 步同步候选的消费帧号。签发、缓存与屏幕呈现的边界见 [BPK4](live-particle-settings.md)。

### 4.70 项目工具栏和静态 BEUI1

- `@Editor.Toolbar` 注册的按钮与现有 `Editor/toolbar.beui` 一起校验。静态文件的首行是 `BEUI1`，其后最多 128 项。各列为 `id / tint / action / en / zh / zone`，用制表符分隔。ID 全局唯一，匹配 `[a-z][a-z0-9_]{0,31}`。默认位置是 `top`。
- `Dropdown` 选择 `top`、`left`、`right`、`play-before`、`play-after`、`scene`、`game` 或 `inspector`。子项指定此前出现的 `group:<id>`。拒绝空组、前向引用、嵌套和重复 ID。
- `tools/editor-tool.ps1 -Project <绝对路径> -Command <id>` 只处理已确认的静态 `Run` 动作，固定执行 `Editor/Commands/<id>.wang`。项目工具栏见[工程工具](projects.md#可信工程的编辑器工具)。

### 4.71 be.scene/1 父子变换（构建期）

- `parent` 缺省或 null 表示根；其他值必须是 0..9223372036854775807 的整数 ID。同一子树必须连续，按先序排列，根深度 0，最大深度 32。父节点的局部 scale.x 与 scale.z 必须相等。边的两端均不得 spin，且 actor 槽相同（省略等于 0）；其他属性不继承。
- 世界位置 = 父世界位置 + 父世界 Ry × (父世界缩放逐轴乘局部位置)，正 yaw 令 +X 转向 −Z。世界 yaw 相加、scale 逐轴相乘；局部与世界位置及 yaw 均为有限数且绝对值不超过 10000，scale 每轴为 [0.0001,10000]。不绕回 yaw，不近似剪切。
- `tools/read-scene.ps1` 默认验证并保留局部字段；显式 `-WorldSpace` 返回展平副本，省去 parent，仅作构建输入。混合图元与 GLB 在拆批前统一展平；独立含父子关系的图元场景同样走预烘焙 BE2。文件与运行时顶点布局不变，不提供运行时动态改父级 API。示例与验证见[玩家文档](players.md#父子变换)。

### 4.72 be.scene/1 空物体

- `mesh:"empty"` 是仅有变换的节点。必填 id、name、position、scale，可选 yaw、parent、actor、active；禁止出现 material、rgb、layer、tint、spin、meshIndex（含 null）。ID 1 也不生成渲染默认值。与几何节点一样计入 16384 个节点和 32 层连接限制，遵循 §4.71；actor 仅限制允许连接的父子关系。
- 普通及 `-WorldSpace` 读取均保留空物体。`-InspectActors` 和 `-InspectModels` 只列真实网格绑定。整树计算世界位姿后、拆批前排除空物体；不占 BE2 顶点、材质层或运行时角色槽。只含空物体的文档允许读取，烘焙与玩家构建拒绝并提示 `Scene requires at least one renderable node`。见[用例](players.md#空物体)。

### 4.73 be.scene/1 层级启用状态

- 所有节点可选 `active`，省略为 true，显式值只能是 JSON 布尔。源不得写 `activeInHierarchy`。普通和 `-WorldSpace` 读取均保留全树并返回本地与有效两值；根有效值即本地值，子有效值等于父有效值与本地值的逻辑与。
- 校验父子、世界变换、节点字段和 GLB 依赖时不跳过禁用行。烘焙中禁用 GLB 仍校验文件结构、meshIndex 和所选布局，顶点数值与索引数据在启用并生成三角形时校验。禁用行占用源文件预算，不占 BE2 三角形、材质层或 actor 槽位。
- 查询角色/模型绑定、Live、独立玩家、工程主场景与签名包均只输出有效网格。全部无有效网格时与 §4.72 同样拒绝，保留上次成功产物。激活是创作期筛选，不向 BE2 增加运行时开关。见[用例](players.md#层级启用状态)。

### 4.74 Windows 嵌入式 Game 控制 [partial]

- 仅已挂载并完成命令 3 握手的档案玩家响应 `WM_APP + 31`，`lParam=0` 下的新命令 10–16。各席独立，包括联机观察席。64 位结果为 0 表示失败或不支持。
- 10/11 禁用/恢复游戏键盘，12/13 静音/恢复本席输出，成功返回 1。14 返回 1 加上禁键盘位 2、静音位 4。15/16 返回最近一秒/本次挂载累计成功提交的帧数加 1。详见[玩家协议及复验](player-transport.md)。

### 4.75 Windows 单人 Play 性能流 [partial]

- 仅限 Windows x64、已与直接父窗完成命令 3 握手的独立档案子窗。玩家单写页文件映射 `Local\BlackEngine.Perf.1.<十进制 PID>`；同名对象已存在或创建失败则本次挂载停用，不尝试接管。Editor 只读，按实际子进程生命周期关闭，不跨 PID 或会话复用。
- 全部为小端、8 字节对齐的有符号 int64。共 32832 字节。头 64 字节依次为 `0x42455031, pid, 256, 128, latest, 0, 0, 0`；初始化最后发布魔数，latest 初始 0。解除挂载或正常退出时魔数清零。槽 n 从 1 开始，字节偏移 `64 + ((n-1) % 256) * 128`。
- 槽依次为 `seq, intervalUs, hostUs, simUs, prepareUs, drawUs, presentUs, privateKiB, width, height, flags, mainVertices, particleInstances, tick, sourceSeq, gpuNs`。flags 位权 1 = D3D12（否则 WGL），2 = 精灵（否则三角网格），4 = 本帧非空 Canvas 粒子批（粒子数为正且位未置时是世界空间），8 = Windows 全屏后处理。挂载首帧和回放后首个正常帧间隔为 0；内存 0、tick −1 表示不可用。单位和范围见[采样口径](player-transport.md#单人-play-性能与绘制事件)。
- 末两项（从 0 计第 14、15 项，槽内偏移 112、120）是可选的延迟 GPU 结果，不改变映射版本和槽宽。`0, 0` 表示本槽无回传（包括旧玩家），不表示 GPU 用时为零。槽 n 只能携带 `1 ≤ sourceSeq < n`、`n − sourceSeq ≤ 255` 且 `0 < gpuNs ≤ 60000000000` 的一对值；纳秒耗时归属同一次挂载中的 `sourceSeq`，不归属 n。丢弃无效组合和已被覆盖的源帧，不用主线程数据补齐。
- 写者用 `InterlockedExchange64` 依次发布 seq = −n、写入负载、seq = n、latest = n。读者校验头、实际 PID 与记录范围，两次读取 seq 包围负载读取，只有均为目标正序号才采用；落后超过 256 帧时跳过已覆盖帧，不能插值补帧。命名映射不是身份认证或控制信道。
- [批次回放](player-transport.md#原玩家批次回放)另走 `WM_APP + 33`（32801），限上述已握手的单机子窗。`(wParam, lParam) = (阶段, seq)`：1 清屏，2 加主批，3 再加粒子批（空批拒绝），6 应用全屏后处理（未编入则拒绝），4 完整呈现。返回 1 仅指接受；`(5, 0)` 的有符号 64 位结果为已呈现的 `seq × 8 + 阶段`、0 未应用或 −1 失效；`(0, 0)` 取消。帧号不是逻辑 tick、槽下标或 Stats 计数。玩家本地最多保留 256 帧绘制输入；回放时成功呈现计入 Stats，但不推进模拟或性能流。过期、资源改变或尺寸不匹配时不能复用旧帧。

### 4.76 WebGPU 导出与后处理 [partial]

- 可信工程由 Editor 明确触发。浏览器调用 tools/export-web.ps1 -Project，小游戏调用 tools/mini-game.ps1 -Project … -Platform wechat|douyin -GraphicsBackend webgpu。浏览器为 WebGPU + HTML / Wasm；小游戏为宿主原生 WebGPU + 本地 JS，不使用 WebView、WebGL 或网页入口。
- Editor 使用成功报告中的 platform（web / wechat / douyin）、backend（webgpu）及 output（工程内 build/<平台>-<32 位小写十六进制> 的绝对路径）。应用标识 applicationId 和平台 AppID 不混用。post 为 null 或完整 be.post/1。失败不能替换上次成功导出。
- [后处理](webgpu-web-validation.md#工程后处理)只读取工程 assets/post.json，启用时对合成结果增加一次渲染。小游戏实际绘制区域由整数 left/top/vw/vh（物理像素）定义。统计 gpu.postDraws 是已提交的后处理批次数。后处理参数不进入更新包、存档或代码候选。
- 证据层级：[小游戏](mini-games.md)在模拟平台服务与 Edge 硬件上校验包内渲染；不是官方工具或真机运行证明。
- 小游戏平台 profile 支持 `remote`（CDN `baseUrl` 为不带查询/片段的 HTTPS，或显式回环 HTTP `127.0.0.1`/`localhost`/`[::1]`；默认 `cache:true` 与三类资源）与 `devServer`（`true`/`false` 或 `{enabled,port}`）；`devServer.enabled` 时导出要求 `remote`，入口 `config.remote` 强制改写为 `http://127.0.0.1:<port>` 且 `cache:false`，`-Serve [-ServePort N]` 导出成功后启动内置服务器托管 `<输出>/remote`。发布配置不得保留 devServer 或非回环 HTTP。
- 内置 `tools/hot-server.mjs`/`hot-server.ps1`（`be.ps1 serve`/`be-cli.ps1 serve`）只服务显式物理挂载目录：`feed` 保持热更白名单与 GET-only，`cdn`/`static` 提供 MIME/CORS/HEAD/OPTIONS/ETag/可选 `MaxAge`，`auto` 两者自动路由；默认仅绑定回环，非回环需显式 `-AllowLan`；支持 `-Certificate`/`-PrivateKeyFile` HTTPS、`-Mount [mode:]PREFIX=DIR` 多挂载与 `-OwnerPid` 退出监控。旧 `serve-feed.ps1`/`.mjs` 行为不变。

### 4.77 移动端本地导出 [partial]

- 仅对可信 gameplay 工程调用 tools/export-mobile.ps1 -Project … -Format apk|aab|ios。返回单行 JSON：platform 与格式相同；backend 为 vulkan 或 metal；entry 为 blackengine-game.apk、blackengine-game.aab 或 BlackEngine-iOS.zip。output 为工程内 build/<格式>-<32 位小写十六进制> 的绝对路径，sha256 为单文件摘要，localOnly 为 true；applicationId 是工程应用标识，post 为 null 或完整 be.post/1。
- [后处理](mobile-post-volume.md)采用构建时配置，Android 原生包与 iOS 源码包分别验收。不能把开发签名或源码包标记为可发布。
- 移动 Player 通过 Wang Embed 调用 WBC 入口模块 `BeGameModules_<platform>.wang`，ABI 调用的模块名为空。入口导出 `project_create() -> Session`、`project_frame_api() -> int64`、`project_speed(Session, int64) -> int64` 和 `project_frame(Session, int64, int64) -> List<float64>`。速度 0 恢复构建时速度，1 至 4 设置速度，其他值返回 -1。帧接口 1 直接返回玩法列表，接口 2 更新会话再返回同一列表。Demo2D 另导出 `project_sprites(Session, int64, int64) -> List<float64>`。

### 4.78 编辑器 Spine 预览 [partial]

新版 `src/lib/spine/Runtime.wang` 和 `Equipment.wang` 使用锁定的 Spine2D 包。每个角色独立持有 `runtime.Skinning("gpu"|"cpu")`。桌面 `SpineGL.Stage` 使用 `LoadEquipment(path,pma)`、`AddEquipment(w,h,rgba,pma)`、`Equip(actor,item)` 和 `Wear(actor,folder,spec)` 装备外部图片。装备使用本角色注册的纹理页，按组替换，失败保留已有穿戴。原项目库仅在完整匹配旧版清单后备份升级。详见[外部装备](Spine.md#外部服装与武器)。

以下为旧版 Spine43 接口。

- 同级 Editor 从 packages/spine43 引用 [Spine 4.3 region / mesh 子集](spine43.md)。显式预览使用 bounded_load（相对初始姿态）和 atlas_load（单页 PNG 图集描述）；历史 25D 数据沿用 skeleton_load（绝对局部关键帧）。加载模式不写入 JSON，不得用历史入口重试解析失败的文件。
- regions 输出 slot 顺序的四边形、源矩形、颜色及透明度。regions_into 会覆盖传入批次和其中的四边形；需要历史帧时自行复制。失败返回 false、清空列表并设置错误。图集图片解码、世界透视、画布正交及纹理释放由消费方负责。
- surfaces / surfaces_into 接受混合批次，indices 非空则按三角形绘制 points，influence 查询顶点对单根骨骼的权重。仅 bounded_load 支持 mesh。
- 编辑器预览不代表各平台 Player 自动导入组件，也不包含官方 Runtime、二进制骨架、linkedmesh、deform 时间轴或 IK。

### 4.79 单仓编辑器与工作区

- 编辑器预览解码器上传纹理时将当前 WGL 上下文记录到 `image.owner`。无上下文时不生成纹理。释放和使用必须在原上下文执行。[wang-gui 的嵌套停靠 API](https://github.com/neko233-com/wang-gui/blob/v0.4.0/docs/dock.md) 使用独立的 WGD1 格式，现有编辑器工作区继续使用 BEL5。
- `desktop.capture_size(v)` 仅用于 `--smoke`。最大化客户区不足全高清且显示器可容纳时，切换测试窗口到 1920×1080 无边框客户区，不修改桌面分辨率。无法满足时报告失败。常规启动仍使用工作区最大化。
- 默认工程入口为 `pwsh -NoProfile -File tools/be.ps1 editor <工程目录>`。应用参数为 `--project absolutePath --engine absolutePath`，可选 `--smoke existingDirectory`。构建目标 `build-all`，临时双工程启动检查 `editor smoke`。[editor/wang.toml](../editor/wang.toml) 的 `gui` 指向公开 Git 标签，[editor/wang.lock](../editor/wang.lock) 固定对应提交。其他引擎包仍使用 `../packages`。首次或缺缓存时从仓根运行 `pwsh -NoProfile -File tools/prepare-gui.ps1`。`Get-BeGuiRoot` 只核验本地缓存，缺失或与锁文件不一致时终止构建。编辑器字体来自该包的 `fonts/private`，游戏 [BEF1 字库](font-cook.md) 独立使用引擎 `assets/fonts`。详见[工作区说明](unified-editor.md)。
- `editor/src/Layouts.wang` 暴露 `plan()`、`arrange(plan,book,w,h,right,left,tree,bottom)`、`arrange_size(plan,size,w,h,right,left,tree,bottom)`、`rect(plan,pane)`、`hit(plan,x,y)`、`seam(plan,x,y)`、`drag(plan,edge,dx)`、`move(book,source,target)`。坐标为客户区物理像素，矩形左闭右开。分隔条不属于面板。视图区为 Scene 与 Game，工具区为 Hierarchy、Dock 和 Inspector。ResizeBottom 在原有窗口命中表中对应 ResizeDock。
- `workspace.split_plan(state,ui)` 复用 Session.plan，供视图绘制、鼠标拾取、子窗口定位使用。布局缩略图单独使用 Session.thumbnail。BEL5 在 BEL4 的基础上记录每行 order，0–5 表示工具列排列，+6 为视图靠右，+12 为 Game 在上。512 字节上限，读取 BEL1–4。存储仍通过原路径锁与比较交换写入。
- `editor/src/Stylesheet.wang` 提供 `source(name)`、`parse(text)`、`unity()`、`admin()`、`style()`、`resolve(sheet,out,id,classes,hover,active,focus,disabled)`。规则最多 256 条，按特异性和源码顺序层叠。工程 Editor/theme.css 限 48 KiB，读取失败不采用部分规则。host.decode_text(blob,allowCR) 校验 UTF-8，不接管缓冲所有权。chrome.fill/paint/over 使用 GUI 原点和既有点击矩形。
- `editor/src/Flex.wang` 的 `box(direction)`、`item(id,basis,cross)`、`add(box,item)`、`padding(box,top,right,bottom,left)` 与 `layout(box,x,y,width,height)` 使用原地整数布局。百分比使用万分位 basisPoints。最多 256 项，非法配置时返回 false，说明写入 box.error。toolbar() 和 admin() 为可修改的预设。
- Item 的 hidden 隐藏且不占间隙，autoStart 和 autoEnd 分配每行伸缩后的主轴余量。三者默认 false。工作区 refresh_theme(state) 仅在修订或可读状态变化时返回 true，错误保留上次有效样式。项目可跨 :root 块覆盖同型变量。分组展开后仍限制 256 条规则。
- `editor/src/Dashboard.wang` 的 board() 创建设置概览，begin(board,v,x,y,w,h,under,title,hint) 复用布局，card(board,v,index,title,value,detail) 绘制卡片，navigate(board,key,target) 返回设置页名或空字符串。只能进入 Player、Build、Identification 和 Editor，构建与保存仍通过原有命令处理。
- `Invoke-BeProcess` 新增可选 InputFile 与 ErrorFile，按字节传入 stdin，指定 stderr 文件时使用 CreateNew，保留原有时限及进程树清理语义。编辑器的普通脚本任务按单调时钟限时一小时，交互服务和玩家由其所有者管理。仓库内的离线回放契约不可用于生产构建。

### 4.80 自定义停靠和诊断

- `editor/src/Docktree.wang` 以 tree() 创建五叶四分割的初始树，上限九叶八分割。seed 从旧排列生成，copy(dst,src) 复制。arrange(t,x,y,w,h) 计算物理像素矩形，pane(t,name)、seam(t,index)、horizontal(t,index) 读取结果。move(t,source,target,edge) 接受 left、right、top、bottom、center，resize(t,index,dx,dy) 调整比例。encode(t) 和 decode(t,text) 在默认工具顺序下使用 33 字符的根索引及四条记录，比例分母为 100000。
- `docktree.transfer(tree,tab,target,edge,before)` 单独拆出工具，或在 edge 为 tab 时插入 before 之前，空串追加。group(0..4)、owner、count、tab_at、active、activate 用于定位和切换。Project 所在组固定为 Dock，其余 Dock1..4 可稀疏，完成移动后重新查询 owner。extended 表示需保留顺序或多组，编码以 T 开头。layouts.live_tree(book) 借用当前树，切换档案后重新获取。seam_id、seam_index 和 divider_rect 映射八条缝。layout_session.propose_tool(session,target,edge,x) 接收标签栏相对坐标。
- `editor/src/TabStrip.wang` 的 strip() 创建可复用状态，layout(strip,ids,active,width) 安排最多 64 项。at、hit、insertion、marker 共用相对坐标。previous、next 返回相邻隐藏标签。workspace.tool_visible(state,id) 查询具体工具可见性。workspace.select_tool(state,id) 在调用方更新工具状态后同步组内选择和资源浏览器。
- layouts.custom(book)、commit_tree(book,tree)、arrange_tree(plan,tree,w,h) 与 layout_session.capture_tree(session,plan)、propose(session,source,target,edge)、resize_tree(session,dx,dy)、finish_tree(session,apply) 区分拖动草稿与实际布局。BEL6 为每条非空 BEL5 行追加树或 0，最多 640 字节。BEL1–5 保留 512 字节限制。BEL7 最多 1024 字节，至少一行包含扩展树，必须能规范重编码。布局存储使用原子比较交换。
- workspace.diagnostics(state,ui) 按需返回 `blackengine.debug/1` JSON 字符串。sceneRevision 与 gameRevision 表示文档基线，Dirty 表示当前偏离基线。lastTick 为最后的性能样本 tick，无样本时为 -1。分屏下 panels 提供客户区矩形。扩展布局下另有 toolGroups，键为可见组名，值为该组的活动工具 ID。F8 和 Window 菜单使用 Diagnostics 指令。回放另输出每个模板一行 JSON，见[工作流](creation-workflows.md)。

### 4.81 动画、预览及混合渲染

- [Tween](tween.md) 默认使用独立 Curve 或 Chain，Sequence.clock 也采用 Curve。链式配置共享显式拥有的时钟，内部字段布局已改变，直接构造或访问旧字段的代码需迁移到工厂和快照接口。支持 Tick、TickFrames、绝对 SeekTime、Uid、Kill 与 Snapshot。编辑器预览见 [Tween Preview](tween-preview.md)。
- 显式 TweenPool 的 TweenSpawn、Slot.Id、VecSlot.Id 和 TweenEvent.id 现在是运行时正 int64 UID，池满仍为 -1。ID 不再是数组下标，调用方必须传回完整 UID。TweenIndex 仅供检查。TweenEventAt 与 TweenVec3 返回快照。重启改变 generation，TweenKillCurrent 可同时比对播放代。可变池由单一任务推进，其他任务通过专用 Channel 投递 RequestKill，由持有者 DrainKills。
- 可选包 blackengine-tween 的 World 仍为显式池，容量上限 65536。Add 失败仍返回 0，成功仅使用完整 UID，旧版句柄编码无效。回调期间创建的新实例从下一次更新起推进。单次更新每个实例超过 1024 次循环通知时只发最后一次。
- `animation/Sequence.wang` 由 sequence() 创建。append、join、insert 和同名 _vec3 变体传入序列、轨道名、起止值、时长和缓动编号，insert 额外在序列之后接收开始秒数。interval(s,d)、set_loops(s,plays,yoyo)、play、pause、restart、seek(s,seconds)、advance(s,dt) 返回成功状态。value(s,name)、vec3(s,name) 读取，clear(s) 解锁重建。最多 256 条轨道、4096 个片段，同轨禁止重叠，-1 表示无限循环。
- `render/Preview.wang` 提供 stage(w,h)、bind(stage,mesh)、bind_motion(stage,text)、command(stage,cmd)、render(stage)。渲染返回 post.VolumeStats，复用 stage.output。预览时间为毫秒，`blackengine.preview/1` 的帧 hash 用十进制字符串。capture 由 CLI 处理。
- `render/Billboard.wang` 通过 view()、sprite(atlas,mask) 构造，prepare(view,camera,image) 返回有效性，draw(view,image,sprite) 返回像素数，和网格共用深度缓冲。详见 [2.5D](billboards.md)。
- `scene/WorldStream.wang` 增加 stream_source_set_sized(ws,path,prefab,bytes) 与 stream_tick_grid(ws,cx,cy)。StreamConfig 增加 max_resident_chunks、max_resident_bytes、max_load_bytes、max_unload_bytes。StreamTick 报告 resident_chunks、resident_bytes、load_bytes、unload_bytes、blocked、rejected、cancelled、waiting 和 error，见[世界分块](world-streaming.md)。

### 4.82 可选业务服务

- [Modules.wang](../src/business/Modules.wang) 提供 options()、set_enabled(options,name,on)、provide_spine(options,provider)、open(options)、status(session,name)、enabled(session,name) 与 close(session)。五项初始均关闭。启动失败记录 failed_module 和 error 并回滚本次会话。bus、registry、reference、database、stream、mixer 只在对应服务运行时借用。
- [AutoReference.wang](../src/business/AutoReference.wang) 的 auto_reference(entity) 实现 core.Component。bind、bind_self、unbind 修改别名映射。ready、resolve 按实体及组件类型重新查表。restore 校验后替换绑定，不保留目标对象。
- [Events.wang](../src/business/Events.wang) 使用 bus(channels,capacity,depth) 和 subscribe(bus,channel,owner,route)。unsubscribe、remove_owner、clear_channel、dispose 负责释放。publish 产生调度票据，next、current、report、finish 逐一处理同步快照，错误通过状态码上报。事件路由与处理逻辑分离。
- [ConfigReload.wang](../src/business/ConfigReload.wang) 提供 database()、set_enabled(db,on)、load 和 reload(db,name,rev,source)。refresh(db,name,rev,body,sha256) 校验摘要再发布。revision、needs_reload、count、contains、kind、value、number、boolean 查询状态。snapshot 与 restore 提供显式全库回滚。每表最多 65536 行、128 列、4 MiB。离线 table 命令使用独立私有 wang-excel，协议见[数据接口](business-data.md)。
- [SpineGpu.wang](../src/business/SpineGpu.wang) 的 prepare(skeleton,sheet,capacity) 固定拓扑，open(plan) 或 spine_provider.provider(plan) 管理硬件会话。每批调用 reset、push_pose、dispatch，再由 coordinate 取得坐标。释放使用 close 或交由 modules 会话关闭。WGL 计算路径只负责蒙皮，未覆盖整条绘制管线。

### 4.83 多路音频

- [Duplex.wang](../src/audio/Duplex.wang) 固定 48 kHz。create(inputs,ring,block) 预分配。open(d,source,track,mic) 返回代际句柄，close(d,handle) 释放单路，dispose(d) 关闭会话。write(d,handle,pcm) 接受单声道有符号 PCM16。mix(d,system,frames) 返回复用的交错立体声小端 PCM16 字节。原有 AudioMix 接口不变，AudioMixOverlay(system,frames,mono,music_q15,sfx_q15) 在最终限幅前叠加。
- set_track、set_input、set_duck 使用 Q15 增益。monitor 和 transmit 分别管理本地监听及发送。available、energy、speaking、sample 和 network_sample 读取每路状态及本块内容。麦克风默认不监听、不发送，远端流不可转发。bgm、sfx、narration、voice 分轨，调用方串行驱动。
- [Winmm.wang](../src/audio/Winmm.wang) 为 Windows x64 可选模块。plan、count、query 只规划及查询。open_input(stream,index,frames,depth,owner,consent) 必须显式同意。open_output、poll_input、poll_output、close 由宿主管理。close 返回 false 时保留占用的驱动缓冲并检查 release_error 后重试。浏览器独立入口为 [createDuplex](web-duplex.md)，需要用户手势和音频授权。

### 4.85 编辑器项目面板

- [panel_manifest](../editor/src/PanelManifest.wang) 的 `parse(text)` 返回 Book，`index(book,id)` 未命中返回 -1。版本 BEPANEL1，限制和白名单见[清单格式](../editor/docs/panel-manifest.md)。
- [extension_panel](../editor/src/ExtensionPanel.wang) 提供 `view()`、`active(view)`、`choose(view,id)`、`refresh(view,root)`、`draw`、`handles` 和 `event`。宿主持有每个工作区独立的 View 和 Info，激活前核对修订。事件返回命令名或空串。workspace.refresh_panels(state) 在修订变化时返回 true。F9 打开面板。blackengine.debug/1 增加 panelCount、panelsValid，面板打开时增加 activePanel。
- `stylesheet.viewport(sheet,width)` 设置当前客户区宽度。[grid_layout](../editor/ui-layout/src/GridLayout.wang) 的 cards、auto_fit、card 提供自适应等宽布局，box、padding、column、row、px、fr、minmax、percent、item、place、add、clear、layout 提供[二维布局](../editor/docs/grid.md)。几何计算失败保留上次有效结果。

### 4.86 多人语音和波形

- [voice_session](../src/audio/VoiceSession.wang) 的 create(duplex,peers,frames,window,prefill) 预分配每名远端参与者的窗口。join(session,owner,local) 返回独立句柄。receive(session,handle,grant,seq,pcm) 只接收当前授权的远端单声道 PCM16。mix(session,system) 每次按 frames 推进。leave 和 dispose 只关闭该会话的成员。Duplex.remote_voice(d,h) 检查句柄代次及远端语音标志。
- [voice_controls](voice-controls.md) 管理授权、焦点、讲话键、静音、增益和单次取流。[voice_queue](voice-queue.md) 负责解码后乱序包和丢包处理。一个远端输入只能有一个投递者。会话集成时使用 session.room 管理策略，远端通过 session.receive 投递。宿主负责核验身份、编解码及外部队列失效。
- [waveform](audio-waveform.md) 的 create、begin、push、push_bytes、finish、cancel 支持增量构建。build、build_bytes、clip、mix 从内存构建。low、high、frame_at、column_at、select_range、draw 提供查询和绘制。新增 `be preview audio FILE.wav` 和 `be cui audio FILE.wav`，共享 seek、span 和 capture。blackengine.preview/1 的 audio 帧携带 rate、channels、frames、pcmOffset、first、end、time_ms、span_ms、peakLeft，以及双声道专用 peakRight。

### 4.87 Inspector 音频剪辑

- Project 通过 [browser.wav_path](../editor/src/Browser.wang) 和 wav_info(view,path) 核验相对资产路径。成功时复用 inspect 字段交给 Inspector。匹配 `t:wav` 时仅列 WAV，`t:audio` 与 `t:AudioClip` 仍匹配整个音频分类。
- [audio_peaks](../editor/src/AudioPeaks.wang) 提供 empty、inspect(index,data,size)、advance(index,blocks)、query(index,first,last,channel) 和 close。Index 借用不可变的文件快照指针，只拥有峰值树。查询成功时从 low 和 high 读取有符号极值。先关闭索引再释放源数据。
- [audio_inspector](../editor/src/AudioInspector.wang) 的 view、select、refresh、tick、draw、event、drag、close 和 diagnostics 由工作区调用。选段和缩放见 [audio_range](../editor/docs/audio-range.md)。WinMM 播放和释放见 [audio_player](../editor/docs/audio-player.md)。`editor/tools/test-editor-contract.ps1 -WaveBudget` 使用纯内存样本验证索引上限。
- blackengine.debug/1 在音频检查器打开或播放器待释放时提供 audioPreview。asset 是相对路径。rate 单位为 Hz。channels、frames 和 indexed 分别表示声道数、总采样帧和索引进度。first、last 表示可见范围，start、end 表示选段，均为左闭右开采样帧。head 是当前播放头或下次起点。ready、loop、playing、paused 和 pending 表示状态。error、outputError 和 releaseError 分开报告加载、播放和释放错误。

### 4.88 多轨音频诊断与回放

- [duplex](../src/audio/Duplex.wang) 新增 metering(stream,on) 与 peak(stream,track,right)。默认关闭，未启用或读数失效返回 −1，静音返回 0。bgm、sfx、narration、voice 衡量当前块的限幅前峰值，master 为限幅后输出。各轨分别累积左右声道，详见[电平计量](audio-meters.md)。
- audio_system.AudioMixOverlayMetered(system,frames,mono,music_q15,sfx_q15,stems,peaks) 复用调用方缓冲区。stems 为逐帧的四条单声道分轨贡献，peaks 按上述轨道顺序交错十个左右声道值。原混音接口保留。
- [diagnostics](../src/audio/Diagnostics.wang) 的 snapshot(session) 与 snapshot_with_errors(session,captureErrors,outputErrors) 返回 blackengine.audio/1 对象。设备错误 −1 表示没有采样。仅在控制线程按需构造 JSON。字段与隐私边界见[接口说明](audio-diagnostics.md)。
- `be cui mix` 每 20 ms 输出一个 JSON 对象。active 按连接的 WAV 路数计，立体声算一路。工程内 Editor/audio-monitor.json 为单块对象或 blackengine.audio-series/1 紧凑对象，后者固定顺序为 schema、firstMs、blocks。数组含 2 至 500 个连续块，块号从 1 开始。报告上限 384 KiB，序列每块至多 1024 字节，单块独立报告至多 4096 字节。只允许规定字段。离线命令和时间轴见 [F8 音频诊断](../editor/docs/audio-monitor.md)。
- [audio_snapshot](../editor/src/AudioSnapshot.wang) 提供 valid、begin、loading、advance、decode。workspace.monitor_tick(state) 每次最多校验四块，完整通过后才可见。audio_monitor.draw(ui,zh,sample,source,timeline) 绘制数据，pick(ui,timeline) 返回所选下标或 −1。blackengine.debug/1 中的 audioSnapshot 为当前块，多块报告另含 audioTimeMs 和 audioBlocks。

### 4.89 编辑器可视化面板设计器

- [panel_manifest](../editor/src/PanelManifest.wang) 的 `choices(book,kind)` 从解析器白名单生成指标或按钮目标，按钮可引用本清单的页。音频绑定读取 Info.audio 中已校验的 F8 块。AudioMonitor 仅在正式面板触发显式加载。
- [panel_draft](../editor/src/PanelDraft.wang) 的 `open(text,page)` 返回 Draft。encode、select、move、insert、duplicate、remove、update、title、add_page、audio_page、remove_page、undo、redo、can_undo、can_redo、dirty、saved 的参数和约束见[草稿模型](../editor/docs/panel-draft.md)。音频预设为一次操作。
- [panel_storage](../editor/src/PanelStorage.wang) 的 `read(root)`、`save(root,expected,text)` 返回 Snapshot。只允许固定清单路径，空 expected 表示仅新建。失败保持草稿基线，详见[存储边界](../editor/docs/panel-storage.md)。
- [panel_designer](../editor/src/PanelDesigner.wang) 的 `open(root,live)` 返回 Session。工作区只接纳无错误的会话。dirty、draw、event 管理模态编辑，event 返回 true 表示可以关闭。panel_designer_view 的 view、draw、clamp_scroll、reveal、drop_index 提供[视图和拖动几何](../editor/docs/panel-designer.md)。extension_panel 的 preview、pan 仅供独立预览，命中只返回控件序号。

### 4.90 模型与根节点动画检查器

- [mesh_data](../editor/src/MeshData.wang) 的 empty、fail、finish 管理独立位置与索引。mesh_obj.decode(text) 和 mesh_glb.decode(blob,index) 返回 Mesh。models.inspect(blob,index,batches) 借用缓冲返回总网格数，失败清空批次。models.index_at(stream,i) 读取经校验的索引。调用者负责释放 Blob。
- browser.model_path、model_info、model_snapshot 只读 assets 下的 OBJ、GLB 和 clip。mesh_motion.parse(text) 返回 Clip，seek、step、advance 只更新当前预览姿态。mesh_raster.surface、invalidate、render、render_pose 及坐标约定见[离屏转台](../editor/docs/mesh-raster.md)。
- mesh_inspector.view、select、refresh、draw、tick、event、drag、close、diagnostics 管理独立检查器状态。blackengine.debug/1 的 meshPreview 只在选择模型时出现。字段、示例和限制见[检查器说明](../editor/docs/mesh-inspector.md)。

### 4.91 制作管理、资产标签与 Agent 读写

- [project_board](../editor/src/ProjectBoard.wang) 以 parse、encode、report、apply_json 校验 BEPROD1。ProductionBoard 管理 WorkItem、TaggedFile、ProductionDetail、ResourceFlow、ProductionRevision。[字段和变更协议](../editor/docs/project-board-format.md)为编辑器与 PM 共用契约。
- `PanelStorage.ReadBoard(root)` 优先读取 `PM/production.tsv`，缺失时兼容 `Editor/production.tsv`。`SaveBoard(root,expected,text)` 核对原文后只写入 PM。独立 PM 和内置工作台使用同一份账本。浏览、预览和读取旧数据不会自动迁移。
- `PmWindow.New() -> Panel`、`Panel.Open(root,selectedFile)`、`Panel.Input(v) -> bool`、`Draw(p,v,zh)` 与 `Pinned(p,v,zh)` 管理主工作区内的排期和参考图。关闭编辑器释放预览纹理。`Browser.ReferenceOnly(path)` 标记项目相对路径。`Production.Report` 对参考文件返回 `editorOnly=true` 与 `bytes=0`，不计入 LibraryIndex。保留 `--inspect production`、`--inspect library` 和带 `--expect` 的 `--patch production`。
- [blackengine-PM](../pm/README.md) 提供独立的 Windows 宿主。pm_host.read、save、read_pipe、publish、temp_page、window 的生命周期见[本地存储](../pm/docs/storage.md)。report.html、department_report 只读输出。query.select(board,section,role,owner,id,offset,limit) 只构建指定数据，coordination.report 与 economy.report 返回协作和资源诊断。相同查询使用 --since 复用未变化的结果。字段、分页见[按需查询](../pm/docs/query.md)。--pipe 默认回最简提交摘要，--dry-run 仅回预期版本。
- Web 的 createBoardModel 和 createPatch 在浏览器导入导出相同格式。历史只能追加。原生写入必须复核版本并重新校验。玩家构建和更新执行[制作文件隔离](production-metadata.md)。

### 4.92 背景下载、镜头与空间 UI

- Web 的 updates.bundleDownloads() 返回当前整组更新控制器或 null。download 支持可选的 AbortSignal。配置、进度、取消和激活时序见[边玩边下](play-while-downloading.md)。
- [Cinematic](../src/render/Cinematic.wang) 通过 `Create`、`Key`、`Add`、`Seek`、`Develop`、`Render` 和 `RenderTimeline` 复用 Rig。`SampleKeys(keys, ms)` 单独采样位置和光学参数。`Rig.ApplyShot(key, index, aspect)` 安装采样结果。角度单位为度，绝对时间单位为毫秒。详见[镜头轨](cinematic.md)。
- `be.cinematic/1` 只引用同目录的 `.film-scene.json`。 `CinematicTimeline.Decode` 不打开场景文件，`Sample(project, ms, language)` 返回已混合相机与字幕、淡入淡出。重叠时 `blendWeight` 是入镜段的 Q8 权重。 `CinematicPreview.RenderFrame` 按同一绝对时间定位世界并渲染，字幕由调用方显示。
- `be.director/1` 通过 `CinematicPlayback.Open(timelineText, directorText)` 加载。游戏调用 `Post(signal)`、`Step(dtMs, facts)`，每步消费 `session.cues`。镜头采样与剧情推进独立。 `SampleBoundCamera` 可用运行时角色位置与朝向重新定位镜头。
- `LivePresentation.Create()` 返回运行时。`Prepare` / `PrepareWith` 先准备 Timeline、Director、`be.post/1` 与自定义资源，`Apply(revision)` 在宿主安全点切换一代。版本须递增。活跃剧情迁移须保留已触发提示及待处理信号。提示批次只在 `Open` / `Step` 后消费。`ExtensionValidator.Validate(kind, text)` 只校验自定义资源。
- `BEPRES1` 验签使用项目 `BEP1` 签名域。`PresentationFeed.Receiver` 对同一签名头校验三份资源并准备迁移。在线 `Commit` 调用 `LivePresentation.ApplyWith`，先写持久接收凭证，再切换状态。离线 `Restore` 只接受与持久凭证匹配的已验签快照。
- [world_canvas](../src/ui/WorldCanvas.wang) 的 frame(img)、surface(id,w,h) 在初始化时分配缓冲。每帧先用 begin(frame,camera) 准备相机，draw(frame,surface) 写入通过深度和裁剪测试的 UI 像素。refresh、pick、route、cancel 的语义、缓存失效与单指针规则见[世界画布](world-canvas.md)。

### 4.93 停靠、主题变量与按列查询

- [dock_options](../editor/src/DockOptions.wang) 用 create 分配一次。prepare(m,base,source,w,h,zh) 从捕获的树生成同序的 rows 和 labels。propose(m,base,result,i,w,h) 使用同一棵基准树、原始行号和客户区尺寸。失败保持结果不变。见[工具组](../editor/docs/layout-groups.md)。
- [tab_strip](../editor/src/TabStrip.wang) 的 navigate(strip,key) 接收 Left、Right、Home、End，返回工具 ID。drag_direction、drop_slot 使用条内像素，before 将全序列槽位转为插入参照。宿主负责计时、捕获与取消。
- [layout_history](../editor/src/LayoutHistory.wang) 的 create、record、undo、redo、undo_count、redo_count 管理单个会话的 32 对 BEL 快照。undo 和 redo 在没有记录时返回空字符串。layout_session.persist 记录操作，sync 只同步。工作区诊断增加 layoutUndo 和 layoutRedo 计数。
- stylesheet.parse 和 resolve 保持原签名，变量的类型、引用边界和宽度覆盖见[主题变量](../editor/docs/style-variables.md)。
- PM 的 query.field_error(fields) 在命中缓存前检查列名。query.project_tasks(b,role,owner,id,offset,limit,fields) 按需构建列。见[只读查询](../pm/docs/query.md)。

### 4.94 正交场景与画布资产

- [正交网格和精灵](billboards.md)共享同一客户区、相机与完整可见高度。billboard.prepare_ortho(view,cam,img,verticalSize) 填充 View.ortho 和像素密度。prepare 切回透视。两者均使用倒数深度。
- [world_canvas](world-canvas.md) 增加 begin_ortho、retarget、pin 和 Surface 的 opacity、alpha、hitAlpha。Frame.epoch 在取消、重绑和相机失效时递增。[world_input](world-input.md) 的 router、viewport、route、cancel、cancel_all、bind、active 管理独立指针。
- 两个世界 UI 输入入口都在同一指针悬停或收到矛盾边沿时清除其旧按压。单指针 `Route` 清理按压时保持 `Frame.epoch`，`Pick` 仍只读取命中。
- [画布格式与预览](canvas-assets.md)约定 canvas_asset.decode(text) 的 Asset、canvas_stage 的 empty、load、render、probe。browser.canvas_path、canvas_info、canvas_snapshot 只获取资产目录下的有界快照。canvas_inspector 的 view、select、draw、refresh、event、close 和 diagnostics 维护只读会话。选中画布后工作区诊断增加 canvasPreview。
- `be cui canvas` 每次采样返回一行精简 JSON。人用 `be preview canvas` 使用 blackengine.preview/1，包含同一组命中字段、相机参数和恢复该帧的命令。

### 4.95 画布编辑、特效和验收

- [画布编辑](canvas-assets.md)的 canvas_draft.open、dirty、saved、undo、redo、undo_count、redo_count、set_rect、set_style、set_canvas、append、duplicate、remove 操作单一 Draft。canvas_geometry 的 view、arrange、fit、full、clipped、hit、handle、grip、begin、update、cancel、zoom、pan 返回或更新借用的屏幕几何。所有行 ID 从零开始。
- canvas_designer.open(root,view) 创建独立 Session，draw、event、dirty、external、diagnostics 供工作区使用。canvas_designer_view 提供 view、draw、value、reveal 和 clamp_scroll。canvas_inspector.encode_spans 共用有界的矩形缓存。panel_storage.read_canvas(root,path) 与 save_canvas(root,path,expected,text) 都返回 Snapshot。F8 诊断只输出画布数据，工作区快照新增 canvasDesigner。
- CanvasAddParticles(sys,layer,parent,rt,pool,additive) 返回层级节点 ID，失败返回 -1。CanvasSetSiblingIndex(sys,id,index) 仅接受同级范围内的零基索引，返回 bool。CanvasDynamic(sys) 表示纹理是否应随粒子刷新。last_particles 是本次提交的粒子数量。BatchBuilder 公开列表元素只在当前批次内有效。参见[混排](canvas-assets.md#粒子和控件的顺序)。
- [Windows 验收管道](canvas-testing.md)的 Read-Frame 新增互斥参数 -Pointer Move|Down|Up -X -Y。仅隐藏的 Demo2D 验证玩家消费坐标。
- [PM 验收](../pm/docs/acceptance.md)的 acceptance.report(board,revision,plan,results,group) 返回 JSON。--agent --section acceptance 按需接受 --group 和 --results。画布组的步骤和证据见[自动化验收](canvas-testing.md)。

### 4.96 画布合批、设备和图层顺序

- batch_prepare(b) 仅分组，batch_replay(b,img) 每次绘制所有活动项，batch_flush(b,img) 保留按变更绘制的语义。三者返回 int64 批次数。BatchBuilder.raster_pending 表示已分组且等待首次 CPU 绘制。CanvasPrepare(sys) 返回同序的批次数，更新 sys.batch 和 last_* 统计，避免 GPU 路径先执行软件绘制。
- [canvas_gl](gpu-ui.md) 的 open(width,height,capacity) 返回 Device。submit(d,b,background)、readback(d,img)、refresh(d,surface) 返回 bool。close(d) 在所属线程释放。设备记录最后一次成功提交的 calls、quads 及累计 frames、uploads、readbacks。wgl_context 提供 create、release、gl 和 ext 供内部图形后端复用。
- world_canvas.publish(surface) 在完整绘制后发布纹理对应的命中顺序。draw_published(frame,surface) 要求已发布，返回写入的像素数，失败返回 −1。调用方负责决定动态内容何时更新。draw 保持自动刷新行为。
- canvas_draft.can_move(d,delta)、move_sibling(d,delta) 只接受 −1 和 1，move_to(d,target,after) 以同级行号和插入侧定位，均返回 bool。canvas_designer_view.row_at 与 lower_half 解析滚动后的目标行及其上、下半区。canvas_designer.shutdown(session) 在工作区或设计器退出时调用。canvas_device.target、toggle、render、diagnostics 和 close 管理会话的 Target。canvasDesigner.render.backend 为 software 或 wgl，只有取得硬件结果后才提供 drawCalls。
- [画布验收](canvas-testing.md)新增 -CanvasGpu、同级移动及确认操作、parent 和 sibling 断言。单例失败详情见 case-N.json 内的 instruction、state.failedStep、state.reason 和 state.observed。be cui canvas-gpu 的单行输出遵循 blackengine.canvas-gl-check/1。

### 4.97 持久化粒子、图层引用与帧验收

- canvas_asset.decode 读取 BECANVAS1 和 [BECANVAS2](canvas-assets.md)。Asset 新增 nextUid、uids、emitters、particles 和 tick。uid(a,row) 返回 int64，旧格式或无效行返回 0。resolve(a,key) 返回 int64 行号，未解析为 −1。seek(a,tick) 和 canvas_stage.seek(p,tick) 返回 bool。canvas_stage.target_uid(p,target) 返回 int64。
- canvas_emitter.create(spec,w,h,color) 返回 Emitter。检查 error 后绑定 source 和 additive。sample(e,tick) 按绝对动画帧原地更新池。可选 fade 默认关闭。调用方不得同时推进同一个池。
- canvas_draft.Row.uid 与 Draft.nextUid、uidFloor 为 int64。upgrade(d) 返回 bool，resolve(d,uid) 返回 int32，未找到为 −1。用 save_text(d) 取得要写入的字符串，仅在条件写入成功后调用 saved(d)。
- canvas_designer.advance(session,nowMs) 返回是否需要重绘。Session.live 持有当前解析结果，canvas_designer_view.particle_index(id) 定位粒子参数。V2 诊断新增 uid、parentUid、tick、playing、particles。
- canvas 与 canvas-gpu 增加 tick=N。PM 回放支持 click uid:N、seek N 和 expect rgb:X,Y RRGGBB，见[画布验收](canvas-testing.md)。

### 4.98 单行文本控件、输入事件和项目搜索

- [text_field](../src/ui/TextField.wang) 的 create(limit:int64) 返回 Field，anchor、caret 以 Unicode 标量计数。focus(f,value)、select(f,anchor,caret)、compose(f,text)、insert(f,text)、key(f,token) 返回 bool。cancel(f) 撤销预编辑，blur(f) 同时失去焦点。display(f) 返回预览内容，cursor(f) 返回显示光标，value 只含已提交文本。历史最多 32 步。
- text_field_view.draw(surface,f,x,y,w,h,ink,accent) 返回光标的客户区 X。hit(surface,f,x,w,mouseX) 接受绝对坐标并返回正文标量下标。gdi.prepare_line(surface,text) 准备当前文字，line_px 和 line_hit 双向转换，paint_line 按裁剪区域绘制，round_box 绘制圆角矩形。文字缓冲与字体跟随 Surface 释放。
- window_win32.window_poll 增加 text、preedit、cancel_preedit 事件，key 携带 UTF-8 字符串。composition_events(events,result,preedit,hasResult,hasPreedit) 按先提交再预编辑的顺序追加事件。position_ime(win,x,y) 使用客户区坐标，只有拥有焦点的窗口可定位候选框。
- studio.text_event(a,kind,value) 向当前搜索框提交输入，end_search(a) 终止编辑。search_view.draw(s,a,x,y,w,h,prompt) 同步 hit 区域与候选框坐标。browser.shortcut_modifiers(b,code,ctrl,shift,text) 保留 shortcut 的无 Shift 调用方式。query_window(b,room) 以完整字符截取可见范围。start_query_drag 与 query_drag 在工作区为 Project 搜索框管理捕获。
- [原生输入](native-input.md) 入口为 be preview input 和 be cui input。原始证据使用 blackengine.studio-input/1。PM 分组由 pm/input.ps1 读取独立的步骤清单。输出目录增加 index.html，按 PM 复判展示原生用例和最后一帧。标准输出、acceptance.json 和 case-N.json 保持原有结构。

### 工作区分隔条与布局回放

- `src/ui/Workspace.wang` 的 Workspace 持有单个 SplitGesture。以下接口都返回 bool。split_begin(a,id,x,y) 只接受当前可命中的分隔条，split_move(a,x,y) 按按下时坐标和显示尺寸计算，split_finish(a,commit) 提交或恢复。reset_split(a,id) 在没有活动手势时恢复单条默认值。a 为 Workspace，id、x、y 为 int64，commit 为 bool。arrange 改变视口尺寸会撤销尚未提交的手势。
- `editor/src/Layouts.wang` 的 preview_columns(p:Plan,b:Book,w:int64,h:int64,edge:string,dx:int64) 返回 bool 并写入 Plan 的 leftRequest、rightRequest、middleRequest。commit_columns(p:Plan,b:Book,w:int64,h:int64) 保存变更，reset_divider(b:Book,p:Plan,edge:string) 返回是否发生改变。自定义树可调用 `editor/src/Docktree.wang` 的 balance(t:Tree,index:int32) 调整单个分区，返回 bool。布局存储格式不变。
- `blackengine.studio-input/1` 的新记录追加 sidebar、inspector、bottom、selected、tab、mode、gesture、target、pointerX、pointerY。旧报告只支持旧指令。见[原生输入](native-input.md)。
- `be cui docking STEPS.tsv [matrix]` 使用编辑器录制宿主。每套验收记录采用 `blackengine.layout-replay/1`，包含 template、width、height、planSha256、checks、failedStep、reason、observed、trace、frames。失败返回 1，指令校验或运行错误返回 2。详细格式见[布局回放](../editor/docs/layout-replay.md)。

### 编辑器主题与录制验收

- `editor/src/Stylesheet.wang` 的 `resolve_in(sheet:Sheet,out:Style,parentId:string,parentClasses:string,id:string,classes:string,hover:bool,active:bool,focus:bool,disabled:bool)` 匹配一层逻辑容器。旧 `resolve` 只匹配无容器限定的规则。Style 新增 int64 的 topLeft、topRight、bottomRight、bottomLeft。radius 保留简写首值，单角覆盖以后绘制用四个独立字段。
- `editor/src/RoundedBox.wang` 的 scale(w,h,tl,tr,bl,br) 返回 Q16 比例，fit(value,factor) 返回像素，inset(top,bottom,row,h) 返回 Q8 偏移，mix(ink,under,outside) 返回 RGB。参数及返回值均为 int64。`editor/src/Chrome.wang` 新增 fill_corners(v,x,y,w,h,topLeft,topRight,bottomLeft,bottomRight,ink,under) 和 tab_accent(v,t,x,y,w,h)。v 是 gui.Ui，t 是 css.Style，其余参数均为 int64。绘图函数的半径参数按上排、下排传入。
- `editor/src/ProjectTheme.wang` 的 source(name:string) 返回宿主预设字符串。slot(name:string,sheet:css.Sheet) 返回 Slot，name 取 unity 或 admin。refresh(s:Slot,root:string) 返回 bool，观测值变化或错误恢复时为真。diagnostics(s:Slot) 返回 json。workspace.State 用 workStyle、adminStyle 分别持有，工作区诊断中的 styles.unity 和 styles.admin 均包含 file、generation、applied、observed、error。
- `be preview styles PROJECT/Editor [matrix]` 和 `be cui styles PROJECT/Editor [matrix]` 使用固定的 [TSV](../examples/input/styles.steps.tsv)。布局录制协议追加 styles 字段和 expect styles 判断，capture 接受可选 overview、diagnostics、panels。输出和退出码见[分区主题](../editor/docs/responsive-theme.md)。

### 工作区外沿和工具组

- `editor/src/Docktree.wang` 的 move 与 transfer 增加目标 `Workspace`，边名为 left、right、top、bottom。新增 `merge(t:Tree,source:string,target:string,before:string)->bool` 将非空来源组插入另一个组指定标签前。before 为空时追加。活动标签跟随来源，提交后须按工具名重查组号。
- `editor/src/DockOptions.wang` 的 prepare 可接收非空的 Dock、Dock1 到 Dock4。DockMove.edge 为 merge 时使用 before。每个选择都重新检查窗口尺寸和目标最小尺寸。
- `editor/src/DockGuides.wang` 的 create() 返回 Guides。prepare(g:Guides,base:dock.Tree,source:string,tool:string,w:int64,h:int64) 更新预分配的四个候选，tool 为空时操作整组或视口。hit(g:Guides,x:int64,y:int64) 返回 int32，左、右、上、下依次为 0 到 3，未命中为 -1。命中禁用项时应取消投放。`editor/src/LayoutSession.wang` 的 propose_strip(m:Session,source:string,target:string,edge:string,x:int64) 返回 bool。source 非空时尝试整组插入。
- 分栏诊断和 `blackengine.layout-replay/1` 的每步记录增加 toolTabs 和 toolGroups，分别按组名存储有序工具名列表及活动项。expect edge 记录 edgePane，expect together 记录 firstGroup、secondGroup。见[回放语法](../editor/docs/layout-replay.md)。

### 跨工程工作区文件

- `editor/src/Layouts.wang` 增加 `portable(b:Book)->string`、`portable_valid(body:string)->bool` 和 `import_portable(b:Book,body:string,w:int64,h:int64)->bool`。只读写当前行。有效且相同的布局返回 true。自定义树无法完整排布时返回 false 并保留原值。
- `editor/src/LayoutFile.wang` 提供 `read(path:string)->string` 和 `save(path:string,body:string)->bool`。读取失败返回空字符串，仅创建新文件。`layout_dialog.choose(v:gui.Ui,writing:bool,zh:bool)->string` 返回绝对路径，空串代表取消，感叹号代表失败。仅测试替身暴露 `select_path(path:string)`。
- `editor/src/LayoutPreview.wang` 通过 `create()->Preview` 创建独立状态，由 `layout_session.Session.incoming` 持有。`prepare(p:Preview,path:string,body:string,w:int64,h:int64)->bool` 用目标窗口计算预览，失败或调用 `clear(p:Preview)` 后确认信息失效。`classic(p:sizes.Plan,w:int64,h:int64,left:int64,right:int64,bottom:int64)` 接收经典模式的三条分界线坐标。`layout_import_view.draw(v:gui.Ui,p:preview.Preview,zh:bool)` 仅绘制审核面板，操作按钮由工作区分发。
- `be preview layout FILE.bel [matrix]` 和 `be cui layout FILE.bel [matrix]` 使用[内置计划](../examples/input/import-layout.steps.tsv)。`blackengine.layout-replay/1` 增加每步 split 和关键帧的 layoutFile、layoutSha256。汇总 runs 中同名字段指向最后一张关键帧的绝对路径和摘要。经典模式下 Scene 和 Game 共享矩形。详见[布局回放](../editor/docs/layout-replay.md)。

### 容器尺寸、网格与面板验收

- `editor/src/Stylesheet.wang` 增加 `resolve_box(sheet:Sheet,out:Style,name:string,w:int64,h:int64,parentId:string,parentClasses:string,id:string,classes:string,hover:bool,active:bool,focus:bool,disabled:bool)`。空的父 ID 和类表示根控件。尺寸按外框，旧 resolve 和 resolve_in 不匹配容器。Style 新增 columns、rowGap、columnGap 三个 int64，旧 gap 返回 rowGap。见[样式范围](../editor/docs/responsive-theme.md#容器查询与网格)。
- `editor/src/GridLayout.wang`（历史路径，现已移至 `editor/ui-layout/src/GridLayout.wang`）增加 `fit_columns(c:Cards,x:int64,y:int64,width:int64,minWidth:int64,height:int64,columnGap:int64,rowGap:int64,count:int64,columns:int64)->bool`。columns 为 0 采用自动模式，1 到 12 保留等宽轨道。auto_fit 继续使用原签名。
- `editor/src/Flex.wang` 增加 `admin_layout(b:Box,x:int64,y:int64,w:int64,h:int64,columns:int64,columnGap:int64,rowGap:int64,pad:int64)->bool` 和 `adjacent_line(b:Box,index:int32,delta:int32)->int32`。布局区域不含 66 px 的标题栏。dashboard.Board 的 width、height 为完整容器尺寸，columns 为实际列数，surface 为背景色。
- `editor/src/PanelViewport.wang` 的 `create()->Size` 创建每次设计会话独有状态。预览调用 `resolve(s:Size,maxW:int64,maxH:int64)`，预设调用 `preset(s:Size,narrow:bool)`。键入走 `edit(s:Size,axis:string)`、`input(s:Size,text:string)`、`erase(s:Size)`、`accept(s:Size)`，axis 为 w 或 h。拖动走 `start(s:Size,handle:string,x:int64,y:int64)`、`drag(s:Size,x:int64,y:int64)`、`finish(s:Size)`，handle 还允许 both，两类交互均可 `cancel(s:Size)`。panel_designer_view.View 的 size 取代 narrow，`grips(v:gui.Ui,u:View,zh:bool,metrics:int64,buttons:int64)` 在预览剪裁区域之外绘制拖动把手。
- `editor/src/ExtensionPanel.wang` 的 `diagnostics(p:View)->json` 按需返回布局。blackengine.debug/1 和 blackengine.layout-replay/1 增加可选 panelGrid、designerGrid、dashboardGrid。工具 `be preview panels PROJECT/Editor [STEPS.tsv] [matrix]` 和 `be cui panels PROJECT/Editor [STEPS.tsv] [matrix]` 只读面板数据与样式，JSON 汇总新增 manifestSha256 与每例 manifestError。命令语法见[面板设计器](../editor/docs/panel-designer.md#agent-验收)。

## 2026-12-17 增量接口

- [流式资源包](assetbundle.md) 用 `be assetbundle pack|list|read`。Web 模块 `sealBundle(key,entries,write)`、`openBundle(key,source,signal?)`、`httpBundle(url,size)` 使用字节单位。source 提供 size 和 read(offset,length,signal)，返回精确长度的 Uint8Array。打开结果提供 files、stream(id,{from,to,signal}) 和 openWang(id,policy)。BAB1 与 BE4 分离。
- [压缩纹理](texture-pack.md) 用 `be cui texture INPUT.png astc|etc2|bc7 NEW.ktx`。src/assets/TexturePack.wang 的 `pack_rgba(src:bytes,w:int64,h:int64,format:string)->Packed` 与 pack_bgra 返回 ok、reason、levels、data。当前只收不透明像素。
- [精灵裁切与 LOD](render-lod.md) 的 `billboard.sprite_lod(atlas:image.Image,mask:List<int64>)->Sprite`、`prepare_lod(s:Sprite)->bool`、`clear_lod(s:Sprite)` 显式管理各精灵的金字塔，level 和 scan_pixels 用于诊断。sprite_mips.build 与 choose 只处理指定子区域和投影尺寸。
- Web `browserGraphics(canvas,gpu,preferred="auto")` 返回 backend、canvas 和可选 reason。WebGPU 路径还返回 device、format 和 context。网页参数 graphics 可为 auto、webgpu、webgl2。导出回执保留 backend=webgpu，新增 fallback=webgl2，实际选择见 canvas.dataset.graphics。微信小游戏的默认回执 backend=auto，抖音保持 webgpu。参见[小游戏](mini-games.md)。iOS 模拟器测试使用 `.app`（不是 `.ipa`）。
- editor.workspace.State 新增 componentOrder 和 floatConsole。component_order.create、begin、sample、finish、traversal 维护窗口内显示顺序。console_float.panel、open、fit、begin、drag、finish、hide、attach 维护客户区浮窗和归组。共享 Console 缓冲区，只在有效跨组转移后保存布局。见[交互回放](../editor/docs/workspace-tools.md)。
- 本地进程守护 Invoke-BeProcess 可接收 `-SlotWaitSeconds 0..30`，默认 0 保留忙时立即拒绝。编译后回放可短暂等待空位，仍受两个执行槽与独立进程期限约束。

## 独立工具窗口与字库（2026-12-17）

- [窗口与分组](../editor/docs/editor-windows.md)使用 editor_windows.create() 返回的 Manager。open、close、dock、reload、tick 和 shutdown 在主循环管理至多八个独立 Ui。dock 成功时返回 `dock:<工具 ID>`，被阻止或窗口不存在时返回空字符串。extension_panel.mount_inspector、fold 和 unfold_path 对每个 View 单独生效。
- BEPANEL2 使用 group、end 和最多八层嵌套。Item.depth、parent、subtreeEnd 均为 int32，parent 为 -1 表示根，subtreeEnd 为开区间上界。panel_draft.into(d,index)、indent(d)、outdent(d) 返回 bool。BEPANEL1 保持可读。
- grid_layout.fit_spans(c,x,y,width,minWidth,height,columnGap,rowGap,count,columns,spans,first) 返回 bool。spans 为 List<int64>，从 first 起取 count 项，0 表示全行，1..12 对应列跨度。stylesheet.Style.columnSpan 默认 1。回放使用 window、capture window、expect windows、expect grid 和 expect cell。
- [内置字库](../assets/fonts/README.md)由 tools/cook-font.ps1 从 assets/fonts 读取 Sans 或 Serif 及其许可。保留 BEF1 输出和 Wang 运行时接口。

## 2026-12-22 可选库源码候选

[四库迁移](../examples/optional-gameplay/Ownership.md)仅适用于未发布源候选。Input.FindState 与 Inventory.FindItem、FindContainer、FindRecipe 返回快照。JSON 的 Get、At、Pointer、Push 和 Set 使用独立值。Tween 不再提供 AddListener 或 World.Listeners，改用 `UpdateWith(w,dt,listener)`、`UpdateFixedWith(w,step,count,listener)`、`CompleteWith(w,handle,listener)`。原 Update、UpdateFixed、Complete 保留。已发布 Git 锁和默认引擎依赖不变。

## 2026-12-22 HandCanvas 对战桌

[卡面与输入](../examples/HandCanvas/Duel.md#卡面视差和键盘对战) 属于示例。新增 `DuelKeys.New() -> Cursor`，`Key(table,k)` 使用 GUI 键码，`Clear(table)` 只撤回键盘选择。`Duel.Find(row,uid) -> int32` 找不到返回 -1。Table 的 FocusCard、FocusAlly、PreviewSlot、PreviewTarget、DismissFocus 管理展示状态，`focusedUnit` 存 UID，`keyboardSlot` 未指定时为 -1。确认沿用 Release。

`Pieces.Finish` 在原 Draw 参数后追加五个 int64。viewX、viewY 使用正负千分位，emphasis 和 sweep 使用 0–1000。layers 为视差 1、粒子 2、彩箔 4 之和。牌背与棋子忽略这五个参数。`Portrait.NewViewer() -> Viewer` 提供 Open、Tick、Draw、Close，单窗口独享，调用者释放共享材质。`Display.Preset(v) -> bool` 在空闲时处理 AppKit 客户区尺寸请求，实际绘制使用下一轮窗口上报的尺寸。

[HandCanvas](../examples/HandCanvas/Duel.md) 无参数运行对战练习，`--collection` 保留收藏页。`Duel.State.Play(card,index)` 按手牌 ID 插入新棋，`Strike(uid,enemyUid)` 只接受棋子身份，`NextTurn()` 恢复法力与攻击权。`Table.Press/Point/Release/Cancel` 使用 1280×720 逻辑坐标。`Fan.Solve` 按微秒更新独立姿态，`Fan.Pick` 命中返回牌 ID 或 0。`Portrait.BattleMaterial(v,body)` 向示例内卡牌与棋子复用既有插画着色代码。对战不使用收藏存档。引擎 Shader2d 的 Report 内部记录诊断，公开签名不变。

示例 `DuelKeys.Cursor.SampleReset(a: table.Table, gate: confirm.Gate, allowed: bool, down: bool, press: bool) -> bool` 在鼠标拖牌或瞄准时禁止重开，持有的 R 须先释放再按下。键盘预览仍可重开。

对战键盘光标在手牌与友方棋子行分别保存 `handAnchor` 卡牌 ID 和 `allyAnchor` 棋子 UID。上下切换恢复仍存在的对象，确认、取消或鼠标接手时清空两项。

## 2026-12-22 HandCanvas 存档与缩图

[收藏存档](../examples/HandCanvas/Collection.md)限定在示例内。`Collection.Encode(s) -> string` 与 `Restore(s,raw) -> bool` 校验 HandCanvas/1 记录。完整校验后由 `EventSystem.ApplyCollection(items,cursor,gold,played,moves)` 更新当前局。`SaveKeys.Gate.Sample(ready,k,saveDown,loadDown)` 返回 0、1、2，分别表示无动作、保存和读取。`SaveSlot.Save(s) -> bool` 原子写入运行根的 `Starfall.save`，`Load(s) -> string` 返回状态文本。普通玩家只在 S、L 有效边沿访问文件。

收藏页的 `EventSystem.RouteMouse(p: event.Pointer, capturedBeforePoll: bool) -> bool` 使用轮询前的原生捕获状态判断释放事件。捕获已丢失时只取消鼠标自己的手势。其他指针继续使用独立 ID。

`Portrait.Still(v,shader,t,item,x,y,side)` 使用静态插画。它与动态 `Thumbnail` 在 detail 模式下按像素覆盖面积缩小，关闭 detail 保留线性对照。独立的放大特写不走此路径。图集、UI 命中边界和引擎公共事件接口保持不变。

## 2026-12-22 HandCanvas 特写

[狐与枫叶](../examples/HandCanvas/README.md#狐与枫叶) 使用示例内 `Ember.Source() -> string` 与 `Seconds(us)`、`LeafX(s)`、`LeafY(s)`、`Gust(s)`、`RearX(s)`。`DuelKeys.Cursor.Handoff(a:table.Table)` 委托 `Table.Handoff()` 清理键盘预览，在实际鼠标命中前保留抬起层。v1 存档保持原格式，恢复前核对每个槽位的物品 ID。

[对战桌移动命中](../examples/HandCanvas/Duel.md#抽牌让位与移动命中) 局限于示例。Fan 的 `Channel() -> Spring`、`Spring.Snap(target: int64) -> int64` 和 `Spring.Step(target: int64, dtUs: int64) -> int64` 供棋子复用。Table 以 UID 保存 Formation.Pose，`AllyX(index: int64)` 与 `AllyY(index: int64)` 返回当前逻辑坐标。示例 `Felt.Draw(v, p, t, drop: bool, slotX: int64)` 末参为合法位置横坐标，零表示隐藏。Duel 规则和引擎输入协议保持不变。

[金龙特写](../examples/HandCanvas/README.md#金龙特写) 的示例材质通过 `Dragon.Source() -> string` 复用锦鲤位置。回读对照入口 `Portrait.HeldDragon(v: gui.Ui, layers: bool) -> gui.MeshShader` 只固定金龙的动画相位，`layers` 控制锦鲤等原有附加层。调用方使用 `Portrait.Release` 释放材质。普通玩家沿用 `Portrait.New`。

[金鳞入水](../examples/HandCanvas/README.md#金鳞入水) 的示例材质入口 `Portrait.Layered(v: gui.Ui, detail: bool, layers: bool, etch: bool, crest: bool) -> gui.MeshShader` 通过 `Solar.Source()` 加入独立锦鲤。最后一项控制 SOLAR 的前景遮挡，`Finish` 始终将其打开。仅在对照回读时关闭。左键关闭特写至抬起期间，`Inspect.Gate.Sample` 消费键盘和指针事件，失焦或重新布局会取消该手势。

[月蛾与日蚀](../examples/HandCanvas/README.md#月蛾与日蚀) 使用示例内 `Portrait.Finish(v: gui.Ui, detail: bool, layers: bool, etch: bool)` 编译材质。三个参数分别控制放大插值、附加图层和翼面鳞纹。原 `Material` 入口默认允许鳞纹，按投影行距启用。通过 `Portrait.Release` 释放。特写关闭手势仅在示例 `Inspect.Gate` 内维护，不变更引擎事件协议。

## 2026-12-22 ChronoArena 闪避接招窗口

[闪避接上挑](../examples/ChronoArena/DodgeLink.md) 在示例内复用 WAL1 combat 组。新增必需的 `dodge-link`，DataAsset 类型为 DodgeLink v1，唯一整数字段 `dodgeBufferTicks` 为 1–20 个世界步。旧双对象目录升级时重新导入。示例内 `EnemyAsset.DecodeDodge(key: string, body: string) -> Config` 解析单对象，`Load(root)` 校验完整四对象组。预览 JSON 增加 `dodgeBufferTicks`。`Combat.NewWithCombat(damage: int64, hitStop: int64, dodgeBuffer: int64) -> State` 沿用默认出刀偏移 6，原构造器和历史回放沿用 20。Config、Player 与 State 的字段为 `dodgeBuffer`。运行 `run.ps1 -Mode dodge-proof` 在隔离副本执行批次和普通玩家的 `--dodge-proof`，不改动开发工程数据。

## 2026-12-22 单次动作事件

[ActionTiming](../packages/action-timing/src/ActionTiming.wang) 的 `ValidEvent(last, eventTick) -> bool` 要求零起点和末帧之间有一个事件。整数 `EventDelta(elapsed, eventTick) -> int64` 的负、零、正分别表示蓄力、判定和恢复。只在推进的逻辑步消费。视觉专用的 `PlaybackFrame(elapsed, last, eventTick, referenceTick) -> float64` 以事件为分界映射两段动画，首尾钳制，两个事件都须合法。所有参数均为 int64。

[出刀配置](../examples/ChronoArena/StrikeTiming.md) 使用 WAL1 的第四个必需对象 `player-strike`。示例的 `EnemyAsset.DecodeStrike(key: string, body: string) -> Config` 校验 PlayerStrike v1，预览字段 `strikeOffsetTicks` 为 1–22。Config、Player、State 对应 `strikeOffset: int64`。新增 `Combat.NewWithStrike(damage, hitStop, dodgeBuffer, strikeOffset) -> State`，四参数为 int64。`Restart(s: State) -> State` 保留全部四值，`State.StrikeDelta() -> int64` 按攻击剩余步数计算事件差。旧回放固定 6。升级旧目录重新构建并导入。隔离试验用 `run.ps1 -Mode strike-proof`。

## 2026-12-22 双段命中与取消窗口

[ActionTiming](../packages/action-timing/src/ActionTiming.wang) 以下参数全部为 int64。`ValidCombo(last, first, second, openTick, closeTick) -> bool` 在导入时校验一个或两个严格递增的内部事件和末次事件之后的闭区间。second 为 0 表示单击。`RecoveryStart(first, second, openTick) -> int64` 将 0 开窗值解析为末次事件后一拍。仅对已验证的配置调用 `ContactIndex(elapsed, first, second) -> int64`（无事件 0，否则 1 或 2）及 `CanCancel(elapsed, last, first, second, openTick, closeTick) -> bool`。事件只在世界步推进时分发一次。视觉专用 `PlaybackCombo(elapsed, last, first, second, referenceTick, referenceSecond) -> float64` 对齐首尾与两个参考姿势，单击时沿用 PlaybackFrame。

[PlayerStrike v2](../examples/ChronoArena/ComboTiming.md) 沿用原 GUID。Config、Player、State 追加 int64 的 secondOffset、cancelOpen、cancelClose。预览字段依次为 secondOffsetTicks、cancelOpenTicks、cancelCloseTicks。v1 单字段读取时补 0、0、23。示例新增 `Combat.NewWithCombo(damage, hitStop, dodgeBuffer, strikeOffset, secondOffset, cancelOpen, cancelClose) -> State`、`State.ContactIndex() -> int64`。Restart 和侧翼快照保留全部配置，StrikeDelta 只相对第一击。`CounterPose.AttackFrame(attack, first, second) -> float64` 映射到姿势 6、16。仅 `--combo-proof` 读取双击测试轨迹。

## 2026-12-22 Animator、全身 GLB 与原生蒙皮

[Animator](../packages/BlackEngine-Animator/src/Animator.wang) 和 [Timeline](../packages/BlackEngine-Timeline/src/Timeline.wang) 的公开读值允许调用方保留跨帧快照。帧内只读当前姿态可直接遍历 `st.pose.entries` 的有效前缀。`AnimatorPose(st)` 返回独立快照。`MachineNodeAt(m,i)` 返回含独立片段的节点快照。控制器在创建时固定机器内容，后续编辑应重建控制器。

- `AnimatorPlay(st,ctrl,id:int64,fade_ms:int64) -> bool` 显式切换或重启。`AnimatorAdvance(st,ctrl,dt_ms:int64,input:Map<string,int64>) -> int64` 按注册顺序选择至多一条可用过渡并推进整数毫秒时钟，返回触发数。内置通道采样沿用 `AnimatorUpdate`。
- `AnimatorNextTime(st,ctrl,dt_ms)` 与 `AnimatorNextBlendWeight(ctrl,dt_ms)` 只预测当前播放和混合，不检查新转移。`AnimatorBlendWeight(ctrl)` 及预测结果使用千分制。中断以当前已显示的姿态为起点。首尾权重保留原通道集合，旋转走最短弧。
- `TimelineSample(tl,st,out:TimelineBuffer) -> int64` 的第三个参数从裸列表迁到 `TimelineBufferNew(capacity:int64)` 的返回值。取 `out.values` 中前返回值项。用同一实例连续采样。`TimelineSeek(st,time_ms:int64) -> bool` 清除旧事件窗口、循环计数及不足 1 ms 的余量。正反向多圈按首次跨越顺序，每个事件键每次推进至多一次。
- [FixedTick.StepperAdvanceLive(s:FixedStepper,dtSecondsMs:int64,tickMs:int64)](fixed-tick.md) 使用 MS_Q，单次最多处理 `MaxSteps` 个完整步，只丢弃超额整步，保留不足一步的插值余量。原 `StepperAdvance` 与 `s.Advance` 继续使用严格时长上限。
- 决斗示例的 [Combat.InBurst(s:State) -> bool](../examples/ChronoArena/src/Combat.wang) 用整数距离平方做闭圆盘判定。弹反提示、动作预判和实际接触共用这一判定。防御成功与否以逻辑接触步为准。

项目资源通过 [Agent CLI](gltf-import.md#蒙皮-glb-预检) 预检。`Library.Matches(group,id,data:bytes) -> bool` 与 [ReadVerified(group,id,maxBytes:int64)](../packages/asset-library/src/Library.wang) 依据受信 WAL1 索引比对对象字节 SHA-256。读取上限取 1 到 67108864，返回 `ObjectBytes{ok,error,data}`，失败时无可用字节。索引身份认证仍由分发层负责。

- [SkinnedAsset.Read(data:bytes)](../packages/wang-gltf/src/SkinnedAsset.wang) 返回 `Asset`，检查 `ok/error`。不同角色只共享只读源。每个角色用 [SkinPose.TryNew(asset)](../packages/wang-gltf/src/SkinPose.wang) 独立分配局部、世界和关节矩阵。`Sample(asset,clip:int32,seconds:float64,weight:float64) -> bool` 以秒采样。`PrepareBlend(asset,clip,seconds,weight,useCurrentAsBlendOrigin)` 和 `PublishPrepared(asset)` 在验证完整姿态后提交一次。`-1` 片段代表绑定姿态。矩阵为列主序，`palette[slot] = world[joints[slot]] * inverseBind[slot]`，外层摆放应用一次。
- [SkeletalAnimator.TryNew(asset,initial:int32,rate:int64)](../src/animation/SkeletalAnimator.wang) 返回 `Player`，`rate` 为每秒 1–1000 步。`Clip(asset,name)`、`Node(asset,name)` 返回零基索引，缺失 -1，重名 -2。`Reset(asset,initial)` 重置两个时钟和事件。`Advance(asset,tick:int64,id:int32,seconds:float64,fadeTicks:int64,restart:bool,notify:bool) -> bool` 输入角色逻辑步、目标片段和视觉秒数。`seconds=-1` 从动作起步循环，非整毫秒周期按原始时长计算。重复当前步幂等，跳步、倒退和错误样本拒绝。`notify` 只在新步上接收一次。`eventAge=-1` 表示没有有效通知。
- [PngDecode.Decode(data,maxPixels:int32)](../src/core/PngDecode.wang) 解码非交错 RGB8/RGBA8，输出左上起始的 RGBA8。`SkinTextures.Decode(asset)` 整组解码，`SkinBatches.Build(asset,limit:int32)` 逐三角形做关节槽重映射。`SkinUpload.TryPrepare(asset,limit)` 组合静止姿态、批次和纹理预检，无需 GL 上下文。
- [SkinnedMeshRenderer](../packages/skinned-mesh/README.md) 为可选桌面 GL 组件。`New(asset,prepared,capacity)` 使用默认材质，`TryCreate(asset,prepared,capacity,vertexSource,fragmentSource)` 使用可信项目着色器，失败返回空集合。`Stage(pose)` 返回帧内槽号，0 为绑定姿态，-1 表示拒绝。`Begin/Draw/End` 能在 `Finish` 前多次使用同一姿态。`DisposeFor(window)` 只接受所属上下文。见[原生 HD 实测](../examples/ChronoArena/FullBody.md)。

## 2026-12-22 持续攻击、动画通知和弹反

[程序化关节](../packages/asset-library/src/FbxRig.wang) 使用 `Procedural() -> Rig` 创建空骨架。`Rig.Joint(name:string,parent:int32,x:float64,y:float64,z:float64) -> bool` 按父先子后添加，根为 -1，绑定偏移为父空间坐标。输出按关节顺序每组 16 个列主序数值，作用于关节局部顶点。`Rig.Key(joint:int32,axis:int32,us:int64,value:float64) -> bool` 按通道递增写入绝对局部值，0–2 为 XYZ 平移，3–5 为 XYZ 欧拉角度，时间为非负整数微秒。运行时 `Sample` 与 `CrossFade` 使用秒。`Rig.SameJoints(other:Rig) -> bool` 检查格式、名称、层级和旋转顺序，未比较绑定长度。`Rig.HoldPose(source:Rig) -> bool` 将程序化骨架的最近局部姿态锁存到同构的无曲线骨架，可原地锁存。

[RigPlayback](../packages/asset-library/src/RigPlayback.wang) 的 `New() -> Player` 由调用者初始化 `output` 为无曲线骨架。`Player.Advance(world:int64,id:int64,take:Rig,seconds:float64,fadeTicks:int64,restart:bool,notify:bool) -> bool` 每世界步传入一次已接受的动作与通知边沿。首次直接采样，同步重复调用不改姿态，跳步或倒退返回 false。不同片段使用不同 id，同片段重启显式传 restart。通知年龄 eventAge 为 -1 表示未触发，0 表示刚触发。重开调用 `Reset()`。参考[持剑手](../examples/ChronoArena/WeaponArm.md)。

[ActionTiming](../packages/action-timing/src/ActionTiming.wang) 新增以下纯整数接口，入参均为 int64。

- `ValidInterval(last, startTick, endTick, every) -> bool` 校验内部闭区间和可整除的正间隔。`PulseIndex(elapsed, startTick, endTick, every) -> int64` 返回从 1 起的释放序号，非释放步返回 0。只在推进时结算。
- `Crossed(previous, current, eventTick) -> bool` 判断事件是否落在左开右闭区间。首步以 -1 为前值。
- `ValidSkill(last, first, second, openTick, closeTick, activeStart, activeEnd, pulseEvery, notify, parryTicks) -> bool` 复用双击与闭区间校验。显式开窗必须晚于普通招和终结技的全部判定。通知不得晚于任一招首击，弹反为 1–12 步。

[技能配置](../examples/ChronoArena/SkillTiming.md) 的 PlayerStrike v3 在 v2 后依次追加 activeStartTicks、activeEndTicks、pulseEveryTicks、notifyTicks、parryTicks。Config、Player、State 对应 activeStart、activeEnd、pulseEvery、notify、parryTicks。全零为 v1/v2 兼容路径。普通入口和 Agent CLI 复用校验。旧 Step 仍可调用。

- `Combat.NewWithSkill(damage, hitStop, dodgeBuffer, strikeOffset, secondOffset, cancelOpen, cancelClose, activeStart, activeEnd, pulseEvery, notify, parryTicks) -> State` 均为 int64。Restart 复用配置。由 `StepSkill(s, dx, dz, attack, dodge, slow, field, parry) -> State` 消费布尔弹反边沿。Input.Controls.parry 绑定 K，手柄协议不变。
- `State.CanBranch() -> bool` 只判定当前动作的取消时段，冷却与锁定另判。`State.ParryLead() -> int64` 返回当前场速下到蓄力结束的世界步估计，不可提示时为 0。PARRY_COOLDOWN 和 RIPOSTE_TICKS 各 36。stage 为 0 空闲、1 斩击、2 回斩、3 终结、4 追击。notifyAge 在未发出时为 -1，触发时为 0。notifications 记录次数。视觉通知与采样值不进战斗哈希。

## 2026-12-22 ChronoArena 玩家菜单

[菜单与本地配置](../examples/ChronoArena/Menu.md)仅用于普通交互玩家、飘带和上挑模式。示例内 `PlayerSettings.Load() -> Settings` 返回 `strength` 与 `status`，`Decode(raw: string)` 使用同一记录格式，`Save(strength: int64) -> bool` 只接受 0、50、100。启动时从 Wang 文件根读取 `ChronoArena.settings`。普通入口和 AppKit 夹具共用 `Open() -> Player` 与 `Run(app: Player)`。战斗中 Esc 返回菜单，菜单中 Esc 退出。`run.ps1 -Mode menu-proof` 只使用隔离配置。回放保持固定强度与原有摘要。

## 2026-12-22 ChronoArena 独立玩家

[本地候选](../examples/ChronoArena/Candidate.md) 通过 `run.ps1 -Mode candidate` 检查，`-KeepCandidate` 只保留通过的七文件目录。原生玩家增加非计时的 `--verify-player`，要求原版伤害与停顿，固定使用原版接招窗口和出刀偏移。WAL1 和背景都从 Wang 运行根加载。示例内 `Arena.WithBackdrop(v: gui.Ui, enemies: int64, path: string) -> View` 接受指定的原图路径，`WithCapacity` 保留原默认值。`Capture.RequireBackBuffer(v)`、`Capture.MarkerWidth(v, expected: int64)` 与 `Capture.BackCrc(v, label: string) -> int64` 只用于显式读回，不更改普通回放的采样范围。

## 2026-12-22 ChronoArena 逐帧预算

[预算回放](../examples/ChronoArena/BudgetAttribution.md) 使用 `budget-profile`、`budget-input`、`budget-ab` 与独立 `budget-proof`，固定三名敌人。示例内 `BudgetAttribution.Analyze(b: FrameProfile.Block)` 只统计已写入的帧，预算内包含 8330 µs。`Report(b, label)` 在采集后输出各组均值及超额。输入计时使用 `InputProfile.Samples.Before(b)` 关联已在 present 前越线的相同帧，order 是 focus 的子项。

`BudgetTrial.Early(frame)` 接受从零开始且包含预热的帧号，`Split(src, early)` 仅接受预热后连续四轮的完整块。实验先在当前窗口调用 `Presentation.Renderer.PrepareFlush(v)`，仅 B 开启 `earlyFlush`。额外调用耗时计入后处理，默认关闭。报告中的 present 包含 GUI 尾部提交，未提供 GPU 时间戳。

## 2026-12-22 ChronoArena 闪避接斩

[接续验收](../examples/ChronoArena/Counter.md) 在 `play`、`replay`、`rig-proof`、`stress` 提供独立选项 `-Counter`，与 `-Rigged` 互斥。双人玩家参数为 `--counter` 或 `--counter-replay`。压力玩家使用 `--stress-rig` 和 `--stress-counter`，沿用人数、轮数、强度三个位置参数和多目标场地。独立的 [counter-proof](../examples/ChronoArena/CounterDelivery.md) 验证三条输入和关闪提示，事件注入仅在测试入口。

示例内 `CounterPose.Pose.ObserveState(s: Combat.State)` 统一世界步去重和近身调整。`Pulse.Gate.Feedback(visualUs: int64, pulseUs: int64, strength: int64) -> bool` 写入提示时间并返回脉冲是否触发。`HintAge(visualUs: int64) -> int64` 返回毫秒，未开始时返回 1000。`ClearHint()` 清提示并保留闪光冷却，`Cancel()` 只关闪。

示例内 `Arena.View.CounterDemo(animated: bool)` 启用分段墙、双关节飘带和投影，参数只选择接续动作。每个已执行的固定步后调用 `View.Observe(state: Combat.State)`。它按世界步去重，调用 `CounterPose.Pose.Observe(dodge: int64, attack: int64, worldTick: int64)` 后才应用一次近身调整。重开对局重置姿态。渲染使用同一视图投影矩阵更新 `DuelWall.Bank`，墙高和姿态均不写回战斗状态。

## 2026-12-23 桌面绘制、相机与水体

### 窗口工作区与实时阴影

- [DisplaySurface](../src/graphics/DisplaySurface.wang) 的 `Probe() -> Surface` 查询当前工作区和建议 16:9 逻辑窗口。先检查 `ok/error`，创建窗口后 `Configure(hwnd,dc,rc,minW,minH)`，再 `Measure(hwnd,dc,rc)`。逻辑尺寸为 logicalWidth/Height，背板为 pixelWidth/Height。窗口坐标输入不得再乘场景画质倍数。每帧可用 `Changed(hwnd,w,h)` 判断是否重新测量。macOS 单独报告 CGL 诊断，0×0 不作背板尺寸。见显示验收。
- [ShadowMapGL](../src/graphics/ShadowMapGL.wang) 的 `New(side:int32) -> MapTarget` 在当前兼容 GL 上下文中申请 Depth24 纹理。成对调用 `Begin/End`，中间使用光源投影绘制蒙皮物体并执行透明裁剪，不采样正在写入的目标。结束后再采样 texture，关闭原上下文前 `Dispose()`。

### 角色密度、顶点索引与帧耗

- [MeshIndex](../src/render/MeshIndex.wang) 的 `Compact(data:ptr,count:int64,stride:int64) -> Packed` 在可写缓冲内按首遇顺序压实，所有属性位与填充均参与比较。输入最多 16,777,216 点、1 GiB，步长 4–4096 字节且为 4 的倍数，步长为 8 的倍数时要求 8 字节对齐。原缓冲前 `vertexBytes` 字节由调用方持有。`indices` 为 uint32，上传 `indexBytes` 字节后执行 `Packed.Dispose()`，不释放原缓冲。原角点范围直接交给 [InstanceGL](../src/graphics/InstanceGL.wang) 的 `Device.Elements(mode,start,count,instances)`，内部计算字节偏移，调用方绑定 EBO。
- [ClusterMesh](../src/render/ClusterMesh.wang) 的 `New(step)` 每个材质单独使用。依原三角形顺序 `Add(point,u,v,x,y,z)`，`Build()` 返回选取的原始角点下标。区分 UV 连通分量，合并网格后删除退化和同向重复面。属于有损远景路径，空材质需跳过。与逐位去重的 MeshIndex 分开。
- [SkinPlane](../src/render/SkinPlane.wang) 的 `New()` 后对每个正权重关节调用 `Add(slot,x,y,z)`。仅当所有关节绑定盒经列主序矩阵变换后均在裁剪面外时，`Above(m,nx,ny,nz,limit)` 才允许剔除。适用归一化非负权重的线性蒙皮，非线性变形必须扩大边界或跳过剔除。
- [PoseAtlas](../src/render/PoseAtlas.wang) 的 `New(joints,frames,maxSide)` 规划每行一帧、每关节 4 个 RGBA32F texel。`Write(dst,capacity,slot,matrices)` 写调用方合法字节区，`Slot(instance,tick)` 返回循环相位。仅适用于可共享的动作，独立混合姿态另行上传。
- [CrowdBatch](../src/render/CrowdBatch.wang) 的 `New(capacity,keyCount)`、`Plan.Reset/Add/Seal` 按稠密键稳定分组。键必须覆盖网格、材质、姿态及同组共享状态。透明绘制另行保序。[SkinnedMeshRenderer](../packages/skinned-mesh/src/SkinnedMeshRenderer.wang) 的 `DrawInstances(slot,count,sampleTexture,minimumBlend)` 复用姿态槽；着色器和实例数据由调用方提供。普通 Draw 和 DrawMotion 签名不变。
- [FrameTimerGL](../src/graphics/FrameTimerGL.wang) 的 `Open(capacity)` 只查当前 GL 上下文与交换间隔。`Begin(frame,stage)` 成功才配对 `End()`，区间不可重叠。循环 `Poll()` 后读取 frame、stage 与 ns，记录 pending、dropped。不可用时检查 ready 与 error。仅诊断用 `Finish()` 的墙钟包含驱动与 CPU 开销。退出先 `Dispose()` 再关上下文。[FrameDiff](../src/graphics/FrameDiff.wang) 的 `Measure(a,b)` 比较等长 RGBA8 的 RGB 分量，保留差异像素数、峰值和均方误差。阈值通过不等于逐位一致。详见实测。

### 绘制与分层

- [DrawBatches](../src/render/DrawBatches.wang) 的 `New(maxDraws:int32,dynamicVertices:int32,strideBytes:int32) -> Plan` 预分配记录和可选字节区。`Reset()` 复用，仅读 `draws[0..used)`。`Push` 用于单一三角顶点流，`PushStatic` 只合并同几何、相同区间、连续实例号的相邻命令。`PushRange` 合并外部同一正编号缓冲的连续顶点段，所有权由调用方保留。`PushDynamic` 将紧密顶点复制到计划内缓冲。材质、图元和 pass 必须相同。变更键外状态前调用 `Barrier()`，容量不足或非法输入返回 false。透明物不重排。
- [InstanceGL](../src/graphics/InstanceGL.wang) 的 `Open() -> Device` 绑定当前桌面兼容 GL 上下文的函数。`Preamble(flavor)` 为 GLSL 1.20 提供 BE_INSTANCE。`Draw(mode,start,count,instances)` 以顶点计数，实例数大于 1 时要求驱动支持对应扩展，缺失即报错。着色器负责分配实例数据和首实例偏移。
- [SkyboxGL](../src/graphics/SkyboxGL.wang) 的 `New(size:int32) -> Cube` 分配六面 RGBA16F 立方体。依次 `Begin(face)` 和 `End()`，面序为 +X、−X、+Y、−Y、+Z、−Z，左下为 uv 原点。`Direction` 和 `Source()` 使用相同约定。六面写完才可 `Bind(unit,location)`，采样后 `Unbind()`，上下文关闭前 `Dispose()`。软件 Skybox 路径独立。
- [NativeCameraStack](../src/render/NativeCameraStack.wang) 的 `NativeStackNew()` 创建原生栈。按优先级和注册序消费 `Add(layer,priority,target,clear)`、`Plan(mask)`、`Next(layer)`、`Done()`。层位 1、2、4、8 各注册一次。首层 scene 清 skybox，inherit 继承目标，screen 使用显示缓冲，叠加层不能清屏。宿主负责矩阵、纹理与后处理边界。原软件相机接口保持不变。
- [Water](../packages/BlackEngine-Water/src/Water.wang) 的 `Grid(size:int32,cell:int64)` 创建定点高度场，边长 5–512，网格与位置单位微米，原点在中心。独立场使用 `Impulse`、`Step`、`Height`、`Hash`。`New(size,cell) -> Pool` 提供波场和弹道水滴，按注册顺序 `AddTarget`，再 `Splash(x,z,count,strength)`，`Step(pool,dt_ticks)` 每 tick 为 1/60 秒。首次上传调用 `field.Invalidate()`，`Pack()` 返回 true 时上传 left/top/width/height 的紧密 RGBA8 区域，R、G 分别是当前和前一 tick 高度，字节减 128 后乘 250 微米。见实测。

## 2026-12-22 原生 FBX 角色

重复加载 binary 7400 的本地角色可用 `FbxCache.Load(data:bytes,path:string) -> Result`，其中 `doc` 为 FbxMesh 和 FbxRig 使用的投影，`hit` 表示通过摘要与结构检查的缓存命中。调用方提供独占的可写临时槽位。源文件和数组载荷分别限 128 MiB 才启用缓存，超出时仍按原有解码预算读取。缓存格式 BEFBXR01 只供本机使用，不分发。`FbxCache.Resolve(data:bytes,record:bytes) -> Result` 可在内存中校验或重建，重建后从 `record` 取得待保存内容。仅缓存实现可调用 `Fbx.ReadRigArrays(data:bytes,arrayData:bytes) -> Document`，非空数组必须先核验来源与载荷。此投影跳过未使用的形态、姿态与几何层，完整源校验继续用 `Fbx.Read`。

文件入口 `FbxStream.Open(path:string) -> File` 允许 100 GiB（107,374,182,400 字节）以内的本地普通文件。路径相对 Wang 内容根，不接受符号链接或 FBX 内嵌路径。显式检查 `file.ok`、`file.error`。用 `file.Roots()`、`file.Children(entry)` 取得 `Directory{ok,error,entries}`，每项的 `start/end/children` 都是 int64 绝对偏移，目录读取按 64 KiB 分页。每目录最多 2,097,152 项。7400 文件节点偏移仍为 32 位，7500 至 7999 按 64 位节点头解释。大父节点可继续进入子目录，不必读取整个父节点。

`file.Window(offset:int64,length:int64) -> bytes` 每次读 1 字节至 512 MiB，越界或读取失败后关闭句柄。`file.Decode(entry) -> Document` 对单一完整子树解码，超过 512 MiB 返回失败并允许继续选取子节点。手动读取的等价入口为 `Fbx.ReadSection(data:bytes,offset:int64,version:int64) -> Document`。退出时显式 `file.Close()`。流式目录和选段不保证跨段依赖完整，整包网格、骨骼构建仍需对应对象和连接。见 分段验收。

通用 `Fbx.Read(data:bytes) -> Document` 读取 binary 7400。输入上限 512 MiB，深度 64，节点 2,097,152，属性 8,388,608，数组 1,048,576。单数组最多 33,554,432 个元素、256 MiB，单个 zlib 压缩窗 128 MiB，数组解码累计 1 GiB，单字符串 4 MiB。另按输入、节点、属性和载荷累计 2 GiB 加权预算，各上限不能保证同时达到，实际内存另计。超限返回 `ok=false`、错误原因与空节点表。下游 `FbxMesh.Read` 原有 3,000,000 展开顶点限制独立生效。

新增 `Fbx.ReadMesh(data:bytes) -> Document` 只供 `FbxMesh.Read` 获取静态几何。检查被跳过对象的外层范围，略过动画、姿势、变形器和 Shape 子树的内部载荷，不验证被略过内容。完整校验和骨骼采样须使用 `Read`。验收见 AnimGirl。

[角色复验](../examples/ChronoArena/Character.md) 使用 `packages/asset-library/src/Fbx.Read(bytes)`、`FbxMesh.Read(model)`、`FbxRig.Read(model,clip)`。输入为 binary 7400。用 `Geometry(rig,id)` 以 int64 ID 查网格，返回 -1 表示缺失。权重按原控制点连续排列，每点四个，索引指向列主序 4×4 矩阵。Sample 的时间单位为秒，起点为首关键帧。Bind 恢复绑定姿势，CrossFade 在兼容的同模型动作间混合，输出到第一个 Rig 的矩阵表。

玩家 `-Mode demo3d-character` 和 `-Mode demo3d-character-proof` 使用本地暂存目录和 OrbitPlayer。OrbitScene.Stage 在后处理前提交庭院，shot 0 为原机位、1 为角色机位、2 为单独特写。Arena.SubmitSky 控制背景取景，Impact.ResolveCharacter 保留亮部，Capture.Region 使用左下角缓冲坐标。原有 Draw、Submit、Resolve、Read 签名不变。

## 2026-12-22 跨场景资源释放

[非阻塞退役](scene-gpu.md#有界非阻塞退役) 为可选路径。空缓存上调用 `Cache.EnableDeferred(v: gui.Ui, objects: int32, batches: int32) -> bool`，范围分别为 1–4096、1–32。失败保留原配置。`Cache.Service(v: gui.Ui) -> bool` 在绘制批次关闭后轮询已提交批次并提交新尾部。返回 true 表示本次服务成功，队列仍可能非空。未启用、绘制中、上下文错误、队满或信号错误时返回 false。回收队列未排空前不得销毁上下文。

独立 Wang 模块 `packages/asset-library/src/Retirement.wang` 通过 `Timeline.Submit(slot: int32) -> bool`、`Test(slot: int32) -> int32`、`Drop(slot: int32)` 管理完成标记。Test 返回 1 表示完成，0 表示暂未完成，其他值触发故障保护。`Create(maxBatches: int32) -> Queue` 创建定长环。`Queue.Seal(driver: Timeline, pending: int32) -> bool` 传入待释放对象总数。`Poll(driver: Timeline) -> int32` 返回调用者应从队首移除的数量。`AfterFinish(driver: Timeline)` 仅在宿主已确认全部提交完成后清理标记。

示例 [SceneGpu](scene-gpu.md) 的 `Create(v: gui.Ui) -> Cache` 绑定当前上下文，`Host { view: gui.Ui, cache: Cache }` 实现下方 Host 接口。`Cache.Drain(v: gui.Ui) -> bool` 有待删对象且上下文不符、纹理批次打开或顶点未提交时返回 false。关闭所有绘制批次后再调用。示例内 `ResidentMesh.Upload(path: string) -> Mesh` 用 id 为零表示拒绝，`Draw(m: Mesh)` 提交，`Delete(m: Mesh)` 只在完成等待后执行。

可选 [SceneAssets](scene-assets.md) 消费已验证的 WAL1 Group。每个 Store 对应一个宿主缓存，加载和卸载时同步借用同一 Host。场景名相同则原子替换，不同则叠加。别名按完整对象路径合并，每个场景各持一份引用。零句柄表示缺失，正句柄仅在所属 Store 内有效，最后一次释放后永久失效。

```wang
// packages/asset-library/src/SceneAssets.wang
pub interface Host {
    fn Acquire(handle: int64, path: string) -> bool;
    fn Release(handle: int64, path: string);
}
pub fn Create() -> Store
pub fn Load(s: Store, name: string, group: lib.Group, ids: [string], host: Host) -> bool
pub fn Unload(s: Store, name: string, host: Host) -> bool
pub fn Handle(s: Store, name: string, id: string) -> int64
pub fn IsAlive(s: Store, handle: int64) -> bool
pub fn Refs(s: Store, handle: int64) -> int64
pub fn LiveCount(s: Store) -> int64
pub fn LastError(s: Store) -> string
```

## 2026-12-22 可移植美术资源

`be art list PATH [--filter TEXT --skip N --take N]` 返回 `be.art-list/1`。inspect、stage、import 可重复指定 `--select PATH_OR_ID`。选中条目及可解析的依赖以 WAL1 的 art 组为单位合并，无选择时仍替换整组。Unity 目录内存在 Unity GUID 时优先沿用。 `be art scene PROJECT NAME ID assets/NAME.scene` 和 `be art animate PROJECT NAME SKIN_ID CLIP_ID assets/NAME.glb` 只创建新文件。

资源库的 `Art(group,id) -> json` 按摘要读取 `be.art/1`，`Dependency(group,doc,reference) -> string` 只返回已入库的 ID，未匹配时返回空串。 `Pose() -> LocalPose` 与 `LocalPose.Sample(track,phase) -> bool` 在 0 到 1 的进度范围内对源空间的位置、缩放和最短弧四元数插值。

[美术导入](portable-art.md) 的 `be art inspect PATH`、`stage PATH NAME NEW_DIRECTORY`、`import PATH NAME PROJECT` 和 `pull /Game/Path.Object NAME PROJECT [PORT]` 返回 JSON。accepted 为可入库文件数，converted 包含 TGA 转换和 Unreal 原生提取，sources 为仅保留的源文件数，skipped 为未复制数。stage 输出 report.json 和可选的 wang.assets/1 包。import 复用 WAL1 的 art 组，单文件 ID 为 main，Unity ID 为 u 加原始 32 位十六进制 GUID 小写形式，目录内 ID 为 u 加相对路径 SHA-256 的前 32 个小写十六进制字符。失败返回非零，不替换已有索引。

`UnrealPackage.Read(raw:bytes) -> Asset` 解析单个 UE 编辑器包。返回类型、对象名、版本、错误、可提取的扩展名和数据。目录导入结果包含 `requiresExport`、`processed`、`cached` 和 `unique`。只有显式 pull 连接本机 Unreal Editor。`asset-library.ps1 -ArtObjectRoot` 仅接受 art 组和按摘要组织的对象。

## 2026-12-18 工具发行与可选游戏库

- [Windows 工具发行](windows-release.md) 的 `scripts/pack.ps1 [-Version X] [-Msi] [-Plan]` 默认生成 ZIP。`-Msi` 单独选择安装版，`-Plan` 只返回 JSON。入口为 `be pack [plan] [msi]`。旧工具包装器的 `-Player` 分支仍由游戏端负责。
- [资源库](asset-library.md) 提供 `be library list PACKAGE`、`verify PACKAGE GROUP`、`import PACKAGE GROUP PROJECT`。组目录版本为 `wang.assets/1`。项目索引以制表符分隔，首行依次为 WAL1、包名、组名、包版本，后续每行是 ID 和小写 SHA-256 加扩展名。项目消费端用 `lib.create()`、`lib.load(g,root,name,group)`、`lib.read(g,root,name,group,text)`、`lib.path(g,id)` 和 `lib.clear(g)`。查无 ID 返回空串。
- [UI 预设](ui-presets.md) 通过 `minimap`、`hud`、`inventory` 创建独立状态，`query` 复用当前地图可见标记，`pick` 返回稳定 ID。像素区域左闭右开，缩放值 1000 代表全图。可使用 `paint_map`、`paint_hud`、`paint_bag` 或由应用渲染。
- [2D Shader](shader2d.md) 使用 `options()`、`valid(o)`、`create(v)`、`draw(v,s,t,o,sx,sy,sw,sh,x,y,w,h)` 与 `release(v,s)`。shader 和纹理必须属于传入的窗口。着色效果走 Windows WGL，未改变游戏 Player 着色器或项目模板。

## 2026-12-18 编辑器可靠性、资源审核和媒体组件

- [文档](../editor/docs/document-history.md) 用 `project.draft(path,text)` 构造内存文档，Document 增加 baseline 和 sizes。工作区持有 sceneDraft、gameDraft 和 rowCache，`recovery.checkpoint(slot,doc)` 比较写入，`workspace.recover_document(s,v,isScene)` 显式恢复，`workspace.allow_close(s,v)` 检查关闭请求。BED1 按行保存标识、工程与路径哈希、原件哈希、草稿哈希和原始正文。仅有标识和 LF 表示已清空。窗口管理器 `attach(manager,ui)` 保存主上下文引用，关闭副窗和轮询后恢复主窗口。
- [区域审核](asset-audit.md) 提供 `be audit check PROJECT REGION/VENDOR` 和 `be audit stage PROJECT REGION/VENDOR NEW_DIRECTORY`。项目图与 player 可选 `-AuditProfile region/vendor`。清单首行 BEAUDIT1、地区、渠道，后续原路径、替代路径，均以制表符分列、LF 结行。Wang 库使用 `create/read/path/variant`，读取失败关闭解析。原件不修改。
- [Text Animation Component](../packages/text-animation/README.md) 使用 `Create`、`Register`、`SetText`、`SetPlain`、`Typewriter`、`Sample`、`Skip` 和 `Restart`。按绝对 tick 采样，结果在 glyphs 与 calls。扩展效果由宿主按 ID 消费，`Glyph.Offset(dx,dy)` 添加偏移。
- [Image View](../packages/image-view/README.md) 用 `camera/wants/request/publish/grab` 管理 front 与 back，`view/crop/mask_alpha/mask_rgba/mask_luma/draw/display` 组合遮罩，WGL 适配器按窗口 `stream/upload/paint/release`。不改变核心 Image ABI。
- [Windows 视频](../packages/video/README.md) 用 `open/read/seek/close` 或 `player/advance/restart`。帧时间单位为微秒。read 返回 1、0、-1 分别表示新帧、结束和错误。播放器拥有可复用的 front 与 back，解码线程负责 close。

## 2026-12-18 资产 GUID 与重构

- [资产 GUID](asset-guid.md) 侧车 `<资产>.meta` 为 UTF-8 无 BOM 的 `{"format":"be.asset/1","guid":"<32位小写UUIDv4>"}\n`。范围是工程 `assets/` 下全部普通文件，资产路径最长 4091。命令 `be asset ensure PROJECT`、`verify PROJECT`、`resolve PROJECT ASSET_OR_GUID`、`refs PROJECT [ASSET_OR_GUID]`、`rename PROJECT ASSET_OR_GUID NEW_NAME`、`move PROJECT ASSET_OR_GUID NEW_PATH` 输出一行 `blackengine.asset/1` JSON。rename/move 支持 `--preview` 和 `--apply --expect SHA256`，按 `planSha256` 绑定资产、侧车、路径及文档改写；预览列出 `changes` 和 `documents` 且不写盘。重构保持 GUID 与侧车字节，原子改写 `blackengine.project.json` 的 entry/scene/graph/preview/gameplay、图的 assets.<id>.scene/texture/audio、图层的 layers[].source、`*.catalog.json` 的 file 与 `be.scene/1` 的 nodes[].mesh 路径并重基被移动文档内部引用；固定启动场景与资源图不可移动。预检失败停止，写入或复检失败会回滚并明确报告恢复错误。详见 [文档](asset-guid.md)。
- 资源图 `blackengine.graph/1` 的 scene/texture/audio 叶子、材质层 `be.layers/1` 的 layers[].source、目录清单 `*.catalog.json` 的 file 与场景 `be.scene/1` 的 `.glb` nodes[].mesh 支持 `guid:<32位小写UUIDv4>`；`read-graph.ps1`、`tools/texture-import.mjs`、`tools/asset-library.ps1` 与 `tools/read-scene.ps1` 仅在含 GUID 引用时扫描文档目录资产 `.meta` 侧车并解析为实际路径（分别交给既有 Source-File、layerPath、Get-LibraryFile/SHA-256 与模型路径/预算校验），侧车格式/重复/未知 GUID 与畸形引用显式拒绝，旧路径行为不变。`be asset pin PROJECT [ASSET_OR_GUID]` 输出一行 `blackengine.asset/1` JSON（action=pin, references, files），原子改写图、材质层、目录清单与场景的路径叶子为 GUID 引用，失败回滚；rename/move 不改写 GUID 引用，verify/refs 支持四类 GUID 引用。manifest 保持字面路径合同：`entry`/`scene`/`graph`/`preview`/`gameplay` 中的 `guid:` 值被 `verify` 显式拒绝，`project-graph.ps1` 仍固定 `assets/main.scene` 与 `assets/game.graph.json`。
- Editor：`editor/src/AssetGuid.wang` 提供 `valid(guid)`、`parse_meta(text)`、`format_meta(guid)`、`reference(guid)`、`caption(zh,guid)`、`safe_asset_path(path)`、`rename_target(path,name)`、`move_target(path,path)`；`editor/src/Browser.wang` 提供 `selected_path(b)`、`guid_at(b,path)`、`copy_guid(b)`、`begin_rename(b)`、`begin_move(b)`、`prompt_key(b,code,ctrl,shift,text)`、`prompt_submit(b)`、`cancel_prompt(b)`、`clear_refactor(b)`、`refresh_after_refactor(b)`，Project 面板对高亮文件有有效侧车时显示 `GUID <guid>` 与 `br:copyguid`，`F2`/`Ctrl+Shift+M` 打开重命名/移动提示，确认后经 `host.asset_refactor(t,engine,root,action,source,target)` 启动可信 `tools/asset-guid.ps1` 并在任务完成后刷新。无窗口编译、4 项 asset_guid 单测与 62 项 browser 单测通过；前台像素/剪贴板/真实按键与 Editor 内重构完成未验。
- Editor 场景读取器：`editor/src/Source.wang` 的 `glb_path(s)` 接受 `guid:<uuid>`；`editor/src/Models.wang` 在加载 GUID 网格时以 `Sys.FsWalk(root/assets)` 查找 `.glb.meta`、经 `host.snapshot(...,1024,true)` 与 `asset_guid.parse_meta` 校验，保留 GUID 作为 `Mesh.path` 键并按解析出的实际 `.glb` 读取/计预算，缺失/坏/重复侧车拒绝。`wang check src/main.wang` 175 模块/3492 函数/315 结构、`Document.test.wang` 8/8 通过；可见窗口模型预览未验。

## 2026-12-18 异步资产加载、FileWatcher 与多场景

- [资产加载与多场景](asset-loading.md)：
- `src/assets/Texture.wang` 新增 `tex_request_async(st,path,priority)`、`tex_complete_async(st,request,img,ok,exists,bytes,stamp,hash,error)`、`tex_present`、`tex_watch`、`tex_poll(st,i,exists,bytes,stamp,hash,img) -> 0/1/2/3/-1`；内容变化在稳定句柄/引用上重编码，Web `web/player.mjs` 的 `asset(path)` 已通过 `createAssetLoader` 异步拉取并缓存。
- `web/texture_runtime.mjs` 提供 `createTextureRuntime({upload,destroy,onSwap})` → `swap(decoded,label,notify)`（latest-wins 异步上传、销毁过期/旧纹理、失败保留旧纹理并计数）、`replace(next,label,notify)`、`close()`、`stats()` 与 `current/generation/version`；`web/player.mjs` 用它管理 WebGPU/WebGL2 纹理换代，并支持 `?watch=assets` 每 1s 经 `assetCache.pollWatches()` 拉取 `base.betex` 变化后重新校验/上传替换。
- `src/assets/Manager.wang` 保留原有同步 API，新增 Map 路径索引与统计（`manager_lookup/hits/misses/reload_count/generation/stamp/hash/present/watched`）、宿主驱动异步队列（`manager_request_async`、`manager_next_request`、`manager_complete_async`、`manager_fail_async`、`manager_cancel_async`、`manager_pending_count`、`manager_request_state/error/handle/path`）、事件（`AssetEvent`、`manager_event_count/event`）与监听轮询（`manager_watch`、`manager_poll` 返回 0/1/2/3/-1、`manager_watch_count`）。内容变化保留句柄/引用并递增 generation/reloads；预算/失败不改旧内容。
- `web/asset_cache.mjs` 提供 `createAssetLoader({fetch,maxBytes,maxEntries,now})` → `load(path,{signal,force})`（始终 Promise、单飞去重、LRU）、`getSync/peekSync`（仅缓存、不 I/O）、`refresh`（内容哈希变化才 reload）、`invalidate/clear`、`watch(path,listener)`、`pollWatches({signal})`、`stats()`、`entryAt`；无隐藏定时器，由宿主帧循环驱动。
- `src/scene/SceneStack.wang` 提供可选附加场景栈：`stack_new(max_active,max_bytes)`、`stack_add(stack,id,path,group,order,enabled)`、`stack_set_enabled/set_group_enabled/set_order`、`stack_load_sync`、`stack_request_async/next_request/complete_async/fail_async/cancel_async`、`stack_refresh_sync`、`stack_unload`、`stack_compose`、`stack_slot_state/error/generation/revision/bytes`、`stack_event_count/event`、`stack_active_count/total_bytes/version`。多场景按 (order, 插入序) 稳定合并，可选组开关自动卸载；大世界分块继续用可选 `src/scene/WorldStream.wang`。



## 2026-12-23 内置可选自动 GI（AutoGi）

[自动全局光照](auto-gi.md) 参考 MagicDawn 静态烘焙管线，但采用更适合纯 Wang 引擎的 CPU 确定性方案：`src/render/AutoGi.wang` 默认关闭，显式 `enabled=true` 或 `PlayerEnableGi`/`EditorEnableGi`/`RenderSceneGi` 开启。自动从可见场景网格推导包围盒、遮挡、平均反照率和探针；太阳/天空直接光、阴影遮罩、多次漫反射反弹、昼夜 `t` 混合、可选方向反射与六向 cubemap 查询、自动 lightmap 图集（逐三角形展开、shelf 打包、边界膨胀、昼夜两张图）。预算超限自动放大间距并置 `degraded=true`，非法配置/三角形或图集超限显式拒绝。渲染管线新增 `RenderSceneGi`/`RenderBandGi` 顶点消费 lightmap/探针/阴影/反射；Player `PlayerEnableGi`/`PlayerDisableGi`/`PlayerSetGiTime`、编辑器 `EditorEnableGi`/`EditorDisableGi`/`EditorSetGiTime` 默认关闭、开启时产生可验证画面差异、关闭恢复默认帧哈希。2026-12-23 macOS arm64：`tests/AutoGi.test.wang` 8/8 与 `tests/AutoGiRender.test.wang` 3/3 在 VM/native 均通过且逐行输出一致，`wang check src/render/AutoGi.wang --ownership` 通过。边界：未实现 GPU compute、UV2/LUV 编辑器展平、接缝修复、纹理压缩编码、PRT/高阶球谐、反射 cubemap 纹理与云烘焙；默认渲染帧未改。

`AutoGiBake(sc: scene.Scene, cfg: AutoGiConfig) -> AutoGiVolume`；`AutoGiSample(v,x,y,z,nx,ny,nz,t)->int64`；`AutoGiShade(v,x,y,z,nx,ny,nz,albedo,t)->int64`；`AutoGiShadowFactor(v,x,y,z,nx,ny,nz)->int64`；`AutoGiReflection(v,x,y,z,dx,dy,dz,t)->int64`；`AutoGiReflectionCubemap(v,x,y,z,t)->List<int64>`；`AutoGiVertexShade(v,x,y,z,nx,ny,nz,tri,t,camx,camy,camz)->float64`；`AutoGiNone()->AutoGiVolume`；`AutoGiBake` 在 `cfg.lightmap=true` 时生成 `AutoGiLightmap{ok,day,night,charts,width,height,texel,dilated,hash}`，`AutoGiLightmapSample(v,chart,x,y,z,t)->int64`；`AutoGiDescribe(v)->string` / `AutoGiLightmapDescribe(lm)->string`。配置字段：`enabled,spacing,max_probes,max_triangles,bounces,sky_color,night_sky_color,shadow_mask,reflections,lightmap,lightmap_size,lightmap_texel,lightmap_dilate`。`pipeline.RenderSceneGi(sc,cam,img,stats,volume,t)->bool`、`RenderBandGi(...,fullHeight,offsetY,volume,t)->bool`；`PlayerBakeGi/EnableGi/DisableGi/GiEnabled/SetGiTime`；`EditorBakeGi/EnableGi/DisableGi/GiEnabled/SetGiTime`。

## 2026-12-21 纹理补全、拖尾丝带、TextAnimation、动态字体与 i18n、依赖图 JSON

- **BC7/ASTC/ETC2**（`src/core/TextureBc7.wang`、`TextureBc7Tables.wang`、`TextureAstc.wang`、`TextureEtc2.wang`、`src/assets/TexturePack.wang`）：
  - `Bc7DecodeBlockRgba(bytes:List<int64>)->List<int64>` / `Bc7DecodeBlock(bytes)->List<int64>` 解码全部 mode 0–7；`Bc7Mode(bytes)->int64`。编码（均返回 16 字节块）：`Bc7EncodeBlockRgba(px)` / `Bc7EncodeBlock(px)`（mode 6 默认）、`Bc7EncodeMode5Rgba(px)`，以及逐模式入口 `Bc7EncodeMode0Rgb(px)`、`Bc7EncodeMode1Rgb(px)`、`Bc7EncodeMode2Rgb(px)`、`Bc7EncodeMode3Rgb(px)`、`Bc7EncodeMode4Rgba(px)`、`Bc7EncodeMode7Rgba(px)`（mode 0–3 入参为打包 RGB 像素，mode 4/5/7 为打包 RGBA 像素）；`Bc7EncodeBlockBestRgba(px)` / `Bc7EncodeBlockBest(px)` 保留 mode 5/6 误差选优（mode 6 赢平局）；`Bc7EncodeBlockOptimalRgba(px)` / `Bc7EncodeBlockOptimal(px)` 全模式候选按解码平方误差选优（非不透明不丢 alpha）。
  - ASTC：`AstcDecodeBlockRgba(bytes)->List<int64>`、`AstcDecodeBlockHdr16(bytes)` / `AstcDecodeBlockHdr(bytes)`、`AstcEncodeBlockRgba(px)->List<int64>`（单分区单平面 LDR，搜索 4×4/4×3/3×4/4×2/2×4/3×3/2×3/3×2 权重网格 9 配置取最低平方误差）、`AstcEncodeBlockGridRgba(px,wx:int64,wy:int64)->List<int64>`（指定网格；不支持返回空表）、`AstcEncodeGridSupported(wx:int64,wy:int64)->bool`；`AstcHeader(bytes)->AstcHeader`、`AstcDecodeWeights(bytes)->AstcWeights` 等诊断保留。`AstcEncodeBlock(px)` 保留不透明入口。
  - ETC2：`Etc2Mode/Etc2BlockValid/Etc2DecodeBlock/Etc2EncodeBlock/Etc2EncodeImage/Etc2ImageMae` 保留（不透明编码现在覆盖 individual/differential/T/H/planar 选优）；新增 `Etc2EncodeTBlock(px)->List<int64>`、`Etc2EncodeHBlock(px)->List<int64>`、`Etc2EncodePlanarBlock(px)->List<int64>`（均返回 8 字节扩展模式块）、`Etc2DecodeAlphaBlock(bytes)->List<int64>`（16 个 alpha 值）、`Etc2EncodeAlphaBlock(alpha)->List<int64>`（8 字节）、`Etc2SizeRgba(w,h)->int64`、`Etc2DecodeBlockRgba(bytes)->List<int64>`（16 字节块：8 B EAC alpha + 8 B ETC2 color）、`Etc2EncodeBlockRgba(px)->List<int64>`。
  - `TexturePack.PackRgba/PackBgra(src:bytes,w:int64,h:int64,format:string)->Packed`：BC7、ASTC、ETC2 均支持非不透明 alpha，生成预乘 alpha 加权 mip；ETC2 不透明块保持 `0x9274`（8 B/块），非不透明写 `GL_COMPRESSED_RGBA8_ETC2_EAC`（`0x9278`，16 B/块，base `0x1908`）。`Packed{ok,reason,levels,data}`。
- **有向拖尾**（`src/game/TrailRibbon.wang`，旧 `Trail.wang` 未改）：`TrailRibbonNew(capacity:int64)->TrailRibbon`、`TrailRibbonNewFor(t:trail.Trail)`、`TrailRibbonBuild(t,r)->int64`、`TrailRibbonVertexAt(r,i)->TrailRibbonVertex`、`TrailRibbonSegmentValid(r,s)->bool`、`TrailRibbonCount/SegmentCount/Triangles/Capacity(r)->int64`、`TrailRibbonTotalLength(r)->float64`、`TrailRibbonSetMaxMiter(r,m:float64)`、`TrailRibbonDraw(r,img)->int64`、`TrailRibbonDrawImage(t,r,img)->int64`。`TrailRibbonVertex{x,y,u,v,width,color,alpha}`；`TrailRibbon{capacity,count,segments,triangles,total_length,max_miter,verts,valid}`。
- **TextAnimation 扩展**（`packages/text-animation/src/Lib.wang`，原 API/字段保留）：新增标签 `[fadeout]`、`[scale]`、`[slide]`、`[jitter]`、`[rainbow]`、`[uppercase]`、`[lowercase]`；`Glyph` 新增 `age`，`Component` 新增 `revealProgress/milestones/words`，`Effect` 新增 `active/progress`；新增 `Milestone{tick,index,kind}`、`Word{first,last}` 与 `GlyphMilestone()/WordMilestone()/CompleteMilestone()`、`NextMilestone(c,tick)->int32`、`MilestonesAtOrBefore(c,tick)->int32`。`[scale from to duration]` 千分比，`[slide dx dy duration]` 偏移，`[jitter amp period seed]`，`[rainbow period step phase]`；`Skip` 将时间型效果落到终态。
- **动态 TTF 文本**（`src/ui/DynamicFont.wang`，旧 `Text.wang`/`FontAtlas.wang` 保留）：
  - `DynamicFontLoad(path:string)->DynamicFont`、`DynamicFontLoadBytes(data:bytes)->DynamicFont`、`DynamicFontIsCff(f)->bool`；失败 `valid=false`、`error` 为 `too_short/not_truetype/cff2_outlines_unsupported/missing_table/cmap_*` 等。读取 `fs.read_byte_buf` 原始字节。支持 TrueType `glyf` 与 OpenType CFF1 (`CFF `, Type 2 charstrings、局部/全局子程序 bias、CID FDArray/FDSelect 0/3、三次曲线转二次近似)。
  - `DynamicFontGlyphIndex(f,ch)->int64`、`DynamicFontOutline(f,ch)->GlyphOutline`、`DynamicFontOutlineGid(f,gid)->GlyphOutline`、`DynamicFontBitmap(f,ch,size:int64)->GlyphBitmap`（size 4..512，8 子行抗锯齿，按 glyph+size 缓存）；`DynamicBitmapHash(bmp)->int64`。
  - `DynamicFontLayout(f,text,size,maxWidth)->DynamicRun`、`DynamicFontDrawAt(f,run,size,img,x,y,rgb)->int64`、`DynamicFontDrawText(...)`、`DynamicFontAscent/LineHeight/AdvancePx/AdvanceGidPx/Checksum/Bytes/Valid/Error`。布局与 `FontStoreDrawText` 先应用 GSUB 连字，再在同行相邻字形间应用 GPOS `kern` 字距；`DynamicPlaced.ch` 对连字为输入簇字符串、`glyphId` 为实际字形，绘制按 `glyphId` 取位图。结构体：`OutlinePoint{x,y,on}`、`GlyphOutline{valid,glyphId,advance,xMin,yMin,xMax,yMax,points,ends}`、`GlyphBitmap{valid,glyphId,size,width,height,offsetX,offsetY,advance,pixels}`、`DynamicPlaced{ch,glyphId,x,y,advance}`、`DynamicRun{width,height,lines,missing,ascent,lineHeight,glyphs}`。
  - GPOS 字距：`DynamicFontKerning(f,leftCh,rightCh)->int64`、`DynamicFontKerningGid(f,leftGid,rightGid)->int64`（字体单位，glyph pair 缓存）、`DynamicFontKerningPx(f,leftCh,rightCh,size)->int64`、`DynamicFontKerningGidPx(f,leftGid,rightGid,size)->int64`（像素对称舍入）、`DynamicFontHasKerning(f)->bool`、`DynamicFontKerningLookupCount(f)->int64`；解析 `GPOS` 的 `kern` Feature LookupList，支持 PairPos format 1/2（Coverage 1/2、ClassDef 1/2）及 Extension lookup type 9，累加 ValueRecord `xAdvance`。
  - GSUB 连字：`DynamicFontMatchLigature(f,firstGid,nextGids)->LigatureMatch`（`LigatureMatch{found,glyphId,components}`）、`DynamicFontHasLigatures(f)->bool`、`DynamicFontLigatureLookupCount(f)->int64`、`DynamicFontBitmapGid(f,gid,size)->GlyphBitmap`、`DynamicFontAdvanceGidPx(f,gid,size)->int64`；解析 `GSUB` 默认 `liga`/`rlig` Feature 的 lookup type 4（LigatureSubst format 1）与 Extension type 7，Coverage 1/2，最多 16 组件。
- **区域字体热加载**（`src/ui/FontHotLoader.wang`）：`FontStoreNew()`、`FontStoreAdd(store,key,path)->FontLoadResult`、`FontStoreLoad(store,key,path,revision)->FontLoadResult`、`FontStoreLoadChecked(...,expectedChecksum)->FontLoadResult`、`FontStoreBind(store,locale,keys:List<string>)->bool`、`FontStoreStackFor/ResolvedKey/Resolve/DrawChar/DrawText`（`FontStoreDrawText` 对同字体相邻字符应用 GSUB 连字与 GPOS 字距）、`FontStoreCount/KeyAt/Has/Face/Path/Revision/Checksum/Bytes/RevisionAll/DefaultKey/SetDefault/Error/ErrorCount/ResetCounters/Summary`、`FontStoreLocale(locale)->string`。`FontLoadResult{ok,key,revision,checksum,bytes,error}`；旧 key 的 `revision` 必须严格递增，checksum 逐字节覆盖完整字体文件，失败不改旧字体。
- **i18n 包**（`packages/i18n`，`blackengine-i18n 0.1.0`，无引擎/IO 依赖）：目录 `CatalogNew/Add/AddWithFallback/Set/SetActive/Load/LoadReplace/ApplyPack*/Lookup*/Format*/Plural*/Coverage*/MissingKeys`；参数 `ArgsNew/Set/SetInt`、`FormatText`/`FormatTextDiag`/`EscapeText`、`NormalizeCode/LanguageOf/LocaleRegion/LocaleScript/Checksum`；字体描述符 `FontBookNew/FontAdd/FontBind/FontUnbind/FontResolve/FontResolveChar/ScriptOfChar/FontStackText/FontLoad/FontLoadChecked/FontSummary` 等。公共 API 全表见 `packages/i18n/README.md`。宿主用 `FontResolveChar` 取描述符路径交给 `FontStoreLoad`。
- **动态字体宿主接线**：`src/Player.wang` 的 `Surface` 新增 `fonts:FontStore`、`locale:string`、`textLayers:List<PlayerTextLayer>`；新增 `PlayerOpenSized(w,h)->Surface`、`PlayerFontStore(surface)->FontStore`、`PlayerLoadFont/PlayerLoadFontChecked(surface,key,path,revision[,expectedChecksum])->FontLoadResult`、`PlayerBindLocale(surface,locale,keys:List<string>)->bool`、`PlayerSetLocale(surface,locale)->bool`、`PlayerLocale(surface)->string`、`PlayerAddText(surface,text,x,y,size,maxWidth,rgb)->int64`（非法返回 `-1`）、`PlayerClearText(surface)`、`PlayerTextCount(surface)->int64`、`PlayerDrawText(surface)->int64`；`PlayerDraw` 追加绘制文本层。`src/editor/Editor.wang` 的 `EditorState` 新增 `fonts:FontStore`、`locale:string`、`text_layers:List<EditorTextLayer>`；新增 `EditorFontStore(st)`、`EditorLoadFont/EditorLoadFontChecked(...)`、`EditorBindLocale(st,locale,keys)`、`EditorSetLocale(st,locale)`、`EditorLocale(st)`、`EditorAddText(st,text,x,y,size,maxWidth,rgb)->int64`、`EditorClearText(st)`、`EditorTextCount(st)->int64`、`EditorDrawTextLayers(st,img)->int64`；`EditorRender` 在面板后叠加文本层。默认 `locale="en-us"`，无效 locale/字体热更回滚保持旧状态；无文本层时既有渲染输出不变。
- **依赖图 JSON**（工具）：Wang CLI `wang package-graph PATH --json [--portable] [--declarations]` 输出 `wang-package-graph/1`、`wang-package-graph/portable-1`（位置身份）、`wang-package-graph/declarations-1`（`--portable` 与 `--declarations` 互斥）。仓库包装 `tools/package-graph.ps1 -Path PATH [-Portable] [-Declarations] [-OutFile FILE]` 与 `be deps [PATH] [-Portable] [-Declarations] [-OutFile FILE]` 严格校验 JSON 无重复键、格式/唯一性/entry/import 目标；失败非零退出。测试 `tools/test-package-graph.ps1` 25 断言。
- 文档：`docs/texture-compression.md`、`docs/trail-ribbon.md`、`docs/dynamic-font.md`、`docs/package-graph.md`、`packages/i18n/README.md`。

## 2026-12-23 默认渲染倍率和动画采样

[RenderDensity](../src/render/RenderDensity.wang) 的 DefaultDensity() 为 2，DefaultPercent() 为 200。ValidDensity 在乘法之前限制倍率和目标尺寸。ScaleRatio 分离窗口逻辑点、场景像素和背板像素。软件入口显式指定的预设和比例保留原意。参见 2× 验收。

[Timeline](../packages/BlackEngine-Timeline/src/Timeline.wang) 的 TimelineSample(tl, st, out) 现在使用 TimelineBufferNew(capacity) 创建的缓冲。旧调用应把裸列表改为这个缓冲，并读取 out.values 的有效前缀。TimelineEventList 返回独立快照。只读事件使用 TimelineEventCount 和 TimelineEventAt。TimelineSeek 清除事件窗口、循环计数和不足 1 ms 的余量。[Animator](../packages/BlackEngine-Animator/src/Animator.wang) 的 AnimatorPose 返回独立姿态快照，实时遍历可以读取当前 pose 的有效前缀。新增 Vec3.NormalizeInto(x,y,z) 只在向量可归一化时就地更新。

## 2026-12-23 vbuilder 默认技能与自动拉取接口

- 默认 skill 真身：`skills/vbuilder/SKILL.md`；本仓 `.opencode/skills/vbuilder/SKILL.md` 与其 SHA-256 一致。语言指向 vbuilder 自有 `.vbuilder` 规范，不使用 `.pipe` / Bob-Pipe。
- `tools/default-skills.ps1 -Action List|Ensure|Materialize [-Project DIR] [-EngineRoot DIR] [-RepoDir DIR] [-RepoUrl URL] [-Branch main] [-Offline] [-NoPull] [-NoBuild] [-SkipProjectCopy]`：输出 `blackengine.default-skills/1` 或 `blackengine.default-skills-materialize/1`（字段 `ok, project, offline, files, ensure`）；在线 `Materialize` 先执行 `ensure` 再写 `.opencode/skills/vbuilder/SKILL.md`，`Offline` 时 `ensure` 为 null。
- `tools/ensure-vbuilder.ps1 [-Action Ensure|Verify] [-EngineRoot DIR] [-RepoDir DIR] [-RepoUrl URL] [-Branch main] [-Wang EXE] [-SmokeCommand spec] [-Offline] [-NoPull] [-NoBuild] [-AllowForeignOrigin]`：默认 checkout 为 EngineRoot 的兄弟目录 `../vbuilder`，远端默认 `https://github.com/neko233-com/vbuilder.git`。stdout 仅一行 `blackengine.vbuilder-ensure/1` JSON（`ok, action, note, repoDir, siblingOfEngine, remote, branch, commit, dirty, pulled, offline, built, buildCached, binary, sha256, compilerSha256, smoke, elapsedMs`）。拒绝嵌套于 EngineRoot、链接路径段、`.git` 文件、origin 不匹配；脏已跟踪文件或非目标分支只 fetch 不 merge；干净目标分支只 `merge --ff-only`。详见 [文档](vbuilder-skill.md)。
- `be skill list`；`be skill ensure|materialize [PROJECT] [--offline] [--no-build] [--no-pull] [--repo-dir DIR] [--repo-url URL]`；`be vbuilder [ensure] [flags]`；`be vbuilder <args...>`（透传已构建二进制时默认 `-NoPull`，`gui` 参数超时 28800 s，其余 600 s）。
- `scripts/desktop-distribution.ps1` 的 `Get-BeDesktopInputs` 新增 `'tools/ensure-vbuilder.ps1'`、`'tools/default-skills.ps1'`、`'skills/vbuilder/SKILL.md'`（Full 内置），不影响 `templates.ps1 -Action Create` 零进程执行契约。
- 可选库候选隔离复验工具：`tools/verify-optional-candidates.ps1 [-WithTests] [-StrictLibraryTests]` 输出 `blackengine.optional-candidates/1` JSON，不修改兄弟库工作树或 `examples/optional-gameplay/wang.lock`。


## 2026-12-26 官方 Agent Skills 模块（默认启用）

- 模块源仓库：`https://github.com/neko233-com/BlackEngine-agent-skills`（公开，`main`，兄弟目录 `BlackEngine-agent-skills`）；`tools/agent-skills.json`（`be.agent-skills-module/1`，`enabled:true`、`url`、`branch`、`siblingDir`、`builtinDir: skills/agent-skills`、`cliDir: tools/agent-skills-cli/src`）。
- 模块 CLI：Wang `src/main.wang`（`Util/Hash/Catalog/Project.wang`）+ 薄入口 `tools/skills.ps1`；命令 `list|catalog|validate|import|update|check|verify|ensure|version`；输出单行 JSON `schema=blackengine.agent-skills/1`（`ok`、`action`、`counts`、`skills`、`changes`、`problems` 等；失败退出码 1，用法 2）。锁文件 `<project>/skills-lock.json`：`version=2`、`manager`、`skills.<name>.{source,sourceType,skillPath,commit,computedHash,installMode,pack,version,dirs,agents}`；`computedHash` 按 open skills CLI 算法（文本 CRLF→LF，跳过 `metadata.json/.git/__pycache__/__pypackages__`，路径 UTF-8 字节排序，`path NUL byteLength NUL content` 的 SHA-256）。
- Agent 目录：`universal`（`.agents/skills`）、`opencode`（`.opencode/skills`）、`claude`（`.claude/skills`）、`cursor`（`.cursor/skills`）、`copilot`（`.github/skills`）、`codex-dir`（`.codex/skills`）、`--dirs` 自定义相对目录；默认 `universal`+`opencode`。`import/update/check/verify` 均接受 `--project DIR`（或位置参数）与 `--agents/--packs/--skills/--dirs/--dry-run/--force/--offline/--no-pull`；`update/check` 在干净 `main` 且 origin 为官方仓库时先 `fetch+merge --ff-only`。
- BlackEngine 集成：`tools/default-skills.ps1 -Action List|Ensure|Materialize|Import|Update|Check|Verify [-Project DIR] [-Agents LIST|all] [-Packs LIST] [-Skills LIST] [-Dirs LIST] [-DryRun] [-Force] [-Offline] [-NoPull] [-NoBuild] [-SkipProjectCopy] [-SkipVBuilderEnsure] [-SkipModuleEnsure] [-ModuleDir DIR] [-ModuleUrl URL] [-ModuleBranch B] [-Builtin]`；`List` 输出 `blackengine.default-skills/1`（`source=module|builtin`、`skills[{id,pack,description,path,default}]`），其余按模块 CLI JSON 输出（`Materialize/Import` 附加 `ensure` 字段保留 vbuilder ensure 结果）。`tools/be.ps1 skill list|ensure|materialize|import|update|check|verify [PROJECT] ...` 转发；`be vbuilder ...` 不变。
- 内置快照与 CLI：`skills/agent-skills/`（core 53 技能 + 精简 `module.json`、`catalog.json`、`agents.json`、`provenance.json`、`snapshot.json`）与 `tools/agent-skills-cli/src/*.wang`；`tools/sync-agent-skills.ps1 [-Check]` 从模块同步/核对（含 `pm/skills/pm-*`、`platforms/*/SKILL.md` 运行期镜像一致）。`tools/ensure-agent-skills.ps1 [-Action Ensure|Verify]` 输出 `blackengine.agent-skills-ensure/1`。`scripts/desktop-distribution.ps1` 的 `Get-BeAgentSkillsInputs` 将上述文件纳入 Full 三目标发行计划。
- 美术/音频规范技能：`blackengine-art-spec`（`img_{module}_{uid}`/`bg_{module}_{uid}.png`/`icon_{module}_{uid}.png`、`ART_SPEC.md`+`art.spec.json`、`scripts/check-art-spec.ps1` 输出 `blackengine.art-spec-check/1`）；`blackengine-audio-spec`（`bgm_`/`voice_`/`sfx_` mp3、`data/audio/{bgm,voice,sfx}.json`、Demo 仅 id 占位禁止合成音、`scripts/check-audio-spec.ps1` 输出 `blackengine.audio-spec-check/1`）。
- 项目 `blackengine.project.json` 可选 `"agentSkills": false` 关闭导入/更新/校验（默认开启）。

## 2026-12-25 纯 Wang BE2/BEM3 解码与 PBR G-buffer 图

- `src/core/SceneFormat.wang`：`DecodeSceneBytes(data:bytes)->SceneStreamResult`，纯 Wang 解码 BE2 与 BEM3，产出与 `PlayerGeometry.SceneStream` 一致的 21（或 120）头 f32 + 每三角形 33 f32 序列；`SceneStreamResult{ok,error,format,values,triangles,behavior,max_layer}`；`ValidBehavior(values:List<float64>)->bool` 校验行为表。`MAX_BYTES` 与 `tools/pack-web.ps1`、`web/geometry.mjs` 统一为 138674680 字节（支持 1048576 三角形 + 65536 分块 + 99 行为 f32）。BE2 仍限 65536 三角形。
- `packages/BlackEngine-ShaderGraph`：`ShaderGraph.wang` 新增 `Bindings{uv,color,time,tex_prefix,tex_suffix}`、`BodyResult{ok,error,body,base,emission}`、`DefaultBindings(target)->Bindings`、`EmitBody(g,target,prefix,b)->BodyResult`，供多阶段/多通道复用；原有 `Wgsl()/Glsl()/Msl()` 输出逐字不变。`PbrGraph.wang` 接受 `be.shadergraph.pbr/1`（`format,name,vertex,g_buffer{base_color,metallic,roughness,normal,emissive}`），槽位为整数千分比或 `be.shadergraph/1` 子图；`Compile/Emit/Wgsl/Glsl/Msl/Example` 输出顶点位移 + 四目标 G-buffer（base_color / metallic_roughness / normal_depth / emissive），分别覆盖 WGSL `@location(0..3)`、GLSL 330 `layout(location = 0..3) out` 与 MSL `[[color(0..3)]]`。顶点纹理采样使用 `textureSampleLevel` / `textureLod` / `sampleLevel`。


## 2026-12-25 wang-embed Web 游戏 ABI、签名档位通道与 ShaderGraph GUI

- **BE-GAME/1**（`src/game/GameProtocol.wang`、`web/gameplay.mjs`、`web/compile-game.ps1`）：`gameplay.wasm` = 当前 Wang Release wasm runtime（`wang_alloc`/`wang_free`/`wang_run_bundle`）+ `\nBEWANG-BUNDLE/1\n` + `bundle.json`。主机把 `(ticks*256 + buttons%256)` 通过 `env.wang_host_now_ms` 传给 `Time.NowMs()`，纯 Wang 入口输出 `BE-GAME/1` + 68 个有限姿态 f32，经 `env.wang_host_print` 捕获并写入 guest `HEAPF32`。`web/gameplay.mjs` 保持 `web/game.mjs` 的 `_BEGameInit/Create/Destroy/Frame/Sprites/Speed/Snapshot/Restore`、`_malloc/_free`、`HEAPU8/HEAPF32` 接口不变。
- **BPQ1**（`tools/publish-bundle.ps1`、`web/bundle.mjs`、`web/updates.mjs`）：签名 BE4 档位覆盖头 `BPQ1:<rollout>:<defaultID>:<tier 0..3>[:<k=v,...>]`，沿用 BPK2 依赖图和 P-256 签名域，整数范围与 `PerformanceProfile.OverrideIssue` 一致，最多 8 项；激活只改呈现倍率和诊断，不改 tick 与玩法状态。
- **ShaderGraph GUI**（`packages/BlackEngine-ShaderGraph/src/GuiEditor.wang`）：`GuiState` 类提供 `GuiSelect/GuiHitTest/GuiMoveNode/GuiDrag/GuiPan/GuiZoom/GuiEditField/GuiAddNode/GuiDeleteNode/GuiUndo`，模块函数 `GuiNew/GuiPreview/GuiPbrEmit/GuiDraw`；每次文档编辑经 `be.shadergraph.editor/1` 事务校验并保留 32 步撤销，布局不影响核心图 hash。


## 2026-12-25 原生 BEM3 加载器与原生 GPU 内核

- 原生宿主 `tools/android/UpdateManifest.java`、`tools/ios/Bem3.swift`、`tools/windows/emit-host.ps1` 与纯 Wang `src/core/SceneFormat.wang` 统一 BEM3 上限 138674680 字节 / 1048576 三角形，解码为 21（或 120）头 f32 + 每三角形 33 f32；BE2 仍限 8650836 字节 / 65536 三角形。
- `src/render/NativeGpuKernels.wang`：`VsmPageTableKernel`、`VisibilityResolveKernel`、`ComputeGiKernel` 分别发射 `msl`、`glsl450`、`hlsl6`，与 WebGPU VSM 页表（4 页 level-1 clipmap）、`r32uint` 可见性缓冲、Fibonacci 光线计算 GI 算法一致；`KernelCode{ok,error,target,source,hash}`。


## 2026-12-25 内网远程构建、无窗口 CI 与显式自更新

- **be.remote-build/1**（`src/tools/RemoteBuildProtocol.wang`、`src/tools/RemoteBuildServer.wang`、`src/tools/RemoteBuildClient.wang`、`tools/remote-build.ps1`）：独立 CI 服务缺省关闭，回环地址 `127.0.0.1:6571`，`allowLan=false`。编辑器不启动此服务，`be remote` 只读配置。非回环监听需显式传入 `--bind`、`--allow-lan` 并使用非默认密码。路由 `GET /health`（免鉴权）、`GET /info`、`GET /jobs`、`POST /jobs`、`GET /jobs/<id>`、`GET /jobs/<id>/log`、`GET /jobs/<id>/artifact`（307 一次性令牌下载）。认证 `Authorization: Basic <Base64(root:password)>` 或 `X-Build-Token`，定长 SHA-256 恒定时间比较；请求体 ≤65536 字节、日志 ≤16384 字节、仅白名单动作 `plan|pack|project|verify`。
- `src/tools/RemoteBuildProtocol.wang`：`Format()->string`、`DefaultPassword()->string`、`DefaultPort()->int64`、`MaxBody()->int64`、`Quote(s:string)->string`、`ParseFlatObject(text:string)->Map<string,string>`、`ConstantTimeEq(a,b:string)->bool`、`Base64SafeDecode(text:string)->string`、`AuthCheck(authorization,tokenHeader,password,token:string)->bool`、`AuthHeader(password:string)->string`、`ConfigDefault()->string`、`ConfigMerge(raw:string)->string`、`JobValidate(raw:string)->string`、`RouteForPlatform(platform,arch:string)->string`、`ReleaseAssetName(version,target:string)->string`、`ParseChecksums(text,name:string)->string`、`StatusJson(id,status,code,message,sha,artifact)->string`。
- **be.ci/1**（`src/tools/BuildCli.wang`、`tools/be-build.ps1`、`tools/be.ps1 ci`）：`-Job <dir>` 或直接 `-Action plan|pack|project|verify [-Target T] [-Version V] [-Project P] [--plan] [--msi]`；单行 JSON，退出码 `0` 成功 / `2` 请求非法 / `3` 平台或策略拒绝 / `4` 构建失败 / `5` 网络或更新失败；仅通过固定 argv 调用 `scripts/pack-universal.ps1` 与 `tools/player.ps1`，不执行请求携带的命令。
- `scripts/pack-universal.ps1 -Target windows-x64|macos-arm64|linux-x64|linux-arm64 [-Version V] [-Msi] [-WithModel:bool] [-WithDownloader:bool] [-Plan]`：输出 `be.pack/1` 计划或 `dist/blackengine-<version>-<target>.zip` + `SHA256SUMS.txt`；Linux 路线仅 `-Plan`。
- **be.update/1**（`src/tools/SelfUpdate.wang`、`tools/update-transport.ps1`、`tools/be.ps1 update check|latest|<version>|rollback [version] [--dry-run] [--install-root DIR]`）：只读检查、显式下载安装与离线回滚；SHA-256 来自 GitHub release digest 或 `SHA256SUMS.txt`，安装前目标目录进程预检，历史写在 `.be/update/history.json` 与 `<installRoot>/.be-update.json`。Windows x64 与 macOS arm64 为完整路线；Linux 保留代码路线但本轮不打包/不验证。


## 2026-12-25 可选 SDK 独立兄弟仓库与宏门控

- **be.sdk-repos/1**（`tools/sdk-repos.json`、`tools/sdk-repos.ps1`、`tools/sdk-macros.ps1`、`src/tools/SdkMacros.wang`）：采用 Unity UPM 风格可选包模型，BlackEngine 核心只保留宏注册表与门控，不含第三方 SDK 或 TeamVoice 源码；`be sdk list|status|ensure [MACRO|all] [--dry-run]` 仅在显式调用时按 README 官方 HTTPS 地址克隆兄弟目录，校验 `origin` 且绝不隐式下载。
- 9 个宏按位排列为 `SDK_ALIPAY`(1)、`SDK_GOOGLE_PLAY`(2)、`SDK_IOS`(4)、`SDK_MINIGAME_WX`(8)、`SDK_PHONE_LOGIN`(16)、`SDK_TAPTAP`(32)、`SDK_TEAMVOICE`(64)、`SDK_TENCENT`(128)、`SDK_WWISE`(256)，`FullMask()=511`。App 与小游戏位值一致。启用宏才暂存源码并生成 `FeatureConfig.wang`。缺库返回 `missing_sibling_repo`。
- [Wwise](sdk-macros.md#wwise) 登记为 `explicitOnly`，批量 `ensure all` 跳过。显式启用时从兄弟仓库暂存 `wwise/Lib.wang` 和 `wwise/Embed.wang`。新增目标 `linux` 仅对 Wwise 开放。原生宿主负责绑定 `BeWwiseV1`，SDK、测试、音库和原生代码不进入宏暂存目录。


## 2026-12-25 AI 分组创作工具与 VFX Prefab 命名

- **blackengine.vfx-prefab/1**（`src/editor/VfxNaming.wang`、`src/editor/VfxStudio.wang`、`src/tools/VfxStudioTool.wang`）：文件名强制为 `vfx_world_{module}_{unique}.prefab`（3D 世界）或 `vfx_ui_{module}_{unique}.prefab`（UI/Canvas）；`module` 为小写 `[a-z][a-z0-9_]{0,31}`（无首尾及连续下划线），`unique` 为小写 `[a-z0-9][a-z0-9]{0,31}`。`Decode(text, filename)` 与 `VfxStudioPanel.Save(path)` 拒绝不符合规范的名称或路径。
- `EditorState.vfx_studio: vfxstudio.VfxStudioPanel`；新增 `EditorVfxOpen`、`EditorVfxOpenText`、`EditorVfxOpenState`、`EditorVfxError`、`EditorVfxFileName`、`EditorVfxDocument`、`EditorVfxLayerCount`、`EditorVfxTextures`、`EditorVfxSelectLayer`、`EditorVfxAddLayer`、`EditorVfxDeleteLayer`、`EditorVfxEditField`、`EditorVfxSetTexture`、`EditorVfxSetFilter`、`EditorVfxSelectTextureAt`、`EditorVfxUndo`、`EditorVfxPreview`、`EditorVfxDraw`、`EditorVfxRuntimeBoundary`、`EditorVfxSave`、`EditorVfxLoad`、`EditorVfxBakeToProject`。
- **blackengine.vfx-textures/1**（`editor/vfx-assets/catalog.json`）：96 张纯 Editor 内置程序化 RGBA 贴图（12 家族 × 8 变体）与 12 份预设，路径始终在 `editor/vfx-assets/`，不进 Player 运行时包；`studio.BakeForProject` 导出到工程时烘焙为 `assets/vfx/textures/<id>.png` 并要求 `RuntimeBoundary(doc)` 为真。
- **blackengine.plugin-tags/1**（`tools/plugin-tags.csv` + 每插件 `tags.csv`）：CSV 自打标签与主索引，AI 分组包含 `BlackEngine-VfxStudio`、`BlackEngine-PixelStudio`、`BlackEngine-AudioStudio`、`BlackEngine-DCC-Blender`、`BlackEngine-MCP-Tripo`、`BlackEngine-MCP-Suno`、`vbuilder`。


## 2026-12-25 命名档位、基准输入与能力探测

- `src/render/QualityRegistry.wang`：`CustomTier{name,settings}`、`QualityRegistry`（`Register(name,base_tier,overrides)->bool`、`Resolve(name,fallback)->QualitySettings`、`Has/Count/NamesText`），上限 8 个命名档位；`BenchmarkGpuScore(frame_us:List<int64>,budget_us:int64)->int64`；`DeviceCaps{max_texture_size,max_color_attachments,max_compute_workgroups,storage_mb,webgpu,metal,vulkan,d3d12}` + `CapabilityTier(caps,device)->int64`。
- `src/Player.wang`：`PlayerSetQualityNamed(surface,reg,name,fallback)->AdjustResult`；`src/editor/Editor.wang`：`EditorSetQualityNamed(st,reg,name,fallback)->bool`。

## 2026-12-25 Editor 绘制期标签缓存

- `src/editor/LabelCache.wang`：`LabelCache{keys:List<int64>,values:List<string>,hits:int64,misses:int64}`、`LabelCacheEmptyKey()->int64`、`LabelCacheNew(slots)->LabelCache`、`LabelCacheGet(cache,slot,key)->string`（命中返回缓存值，未命中返回 "" 并计数）、`LabelCachePut(cache,slot,key,value)->string`、`LabelCacheStats(cache)->string`。
- `src/editor/InspectorEdit.wang`：`InspectorNumericSig(st,field)->int64`（1e-6 量化签名）、`InspectorTrimmedValueText(st,field)->string`。
- `src/editor/Studio.wang`：`Studio.labels:LabelCache`（20 槽）；`src/editor/StudioView.wang` 绘制期仅按签名未命中时构造字符串。

## 2026-12-25 原生 BE4 BPQ1 质量覆盖下发（BEP5）

- `BPQ1:<rollout>:<defaultID>:<tier 0..3>[:<k=v,...>]` 的覆盖键与整数范围统一对齐 `src/render/PerformanceProfile.wang` `OverrideIssue`：14 个键（含 `virtual_shadow_map`），`shadow_map_size 256..16384`、`gi_bounces 0..4`、`visibility_percent 25..400`、`target_fps 30/60/120`；`tools/publish-bundle.ps1`、`web/bundle.mjs`、`tools/update-bundle.ps1` 共用该规范，最多 8 项覆盖。
- 原生 `BEP5` 玩家包（由已签名 BPQ1 目录派生，沿用 BEP2/3/4 的 24 字节头与 SHA-256 尾）：偏移 24..63 为 10×int32 粒子发射器字（全零表示未携带粒子覆盖，保留既有发射器），64..67 为 `int32 tier 0..3`，68..71 为 `uint32 mask`（14 位），72..127 为 14×int32 按规范键序的生效值；载荷起始 128。BEP4 维持 64 字节头，BEP2/BEP3 不变。
- Windows `tools/windows/emit-host.ps1` 校验 tier/mask/14 值范围与 VSM/fps 不变量，`data.id.qualitySettings()` 传给 `ProjectSession::installSettings`；`tools/test-bep5-native.ps1` 直接编译 `emit-host.ps1` 的真实 `BundleData::load` 块验收 BEP5 读回与损坏拒绝。Android `tools/android/BundleStore.java` 与 iOS `tools/ios/BundleFeed.swift` 现解析同一 BPQ1 目录并携带 `[tier, mask, 14 values]` 质量回执（Android `PlayerGame.quality`，iOS `Player.activeQuality`）；原生渲染管线的四档质量缩放与设备读回仍未验证。

## 2026-12-25 两级 BLAS/TLAS 与能力探测

- `src/render/RtSceneAccel.wang`：`RtTransform{tx,ty,tz,scale_q16,cos_q16,sin_q16}`、`RtInstance{blas,xform,mask}`、`RtCaps{backend,hardware_extension,hardware_rt,driver_status,max_instances,max_blas_triangles,max_depth}`、`RtModeResult`、`RtTlasNode`、`RtHit{hit,distance_q16,instance,triangle,rgb}`、`RtSceneAccel`（`Build(blases,instances,caps,requested,max_depth)->bool`、`Trace(ox,oy,oz,dx,dy,dz,max_t)->RtHit`）；`ProbeCaps(backend,hardware_extension)->RtCaps`、`SelectRtMode(caps,requested)->RtModeResult`、`SceneAccelNew()->RtSceneAccel`。无原生驱动绑定时 `hardware_rt=false`，`requested="hardware"` 显式失败，`auto/software` 返回 `mode="bvh2"` 与 `fallback_reason`，不静默冒充硬件 RT。
- `src/render/RayTracingAccel.wang`：`RtAccel.tris:List<RtTri>`、`CopyTri`、`CopyAccel`（所有权严格模式安全拷贝）。
- `web/rt_accel.mjs`：`probeRtCaps(device)`、`selectRtMode(caps,requested)`、`buildTlas(blases,instances,maxDepth)`、`packTlas(tlas)`（48B TLAS 节点 + 64B 实例逆仿射矩阵与元信息）、`createRtSceneAccel`、`destroyRtSceneAccel`、`packParams` 新增 `pad0/pad1`（实例可见性掩码）。`web/rt_scene.wgsl` 为两级 TLAS→BLAS 计算着色器。

## 2026-12-26 原生 Metal BLAS/TLAS 驱动绑定与四档呈现缩放

- `tools/ios/RtAccel.swift`：`BEMetalRtCaps{backend="metal",hardware_extension,hardware_rt,driver_status,maxInstances,maxTriangles}`、`BEProbeMetalRtCaps(device)->BEMetalRtCaps`、`BEMetalRtInstance{blas,transform:[Float]16,mask}`、`BEMetalRtScene(device,queue,meshes,instances)` 用 `MTLPrimitiveAccelerationStructureDescriptor` + `MTLInstanceAccelerationStructureDescriptor` 在 Metal 设备上构建真实 BLAS/TLAS 并等待命令缓冲完成；不支持 RK 的宿主（如 iOS Simulator）显式报告 `supportsRaytracing=false`。Swift 6.4 arm64e debug 代码生成在 `MTLAccelerationStructureInstanceDescriptor` 上有编译器缺陷，须以 `-O` 构建。
- `src/render/RtSceneAccel.wang` 的 `ProbeCaps` 继续只描述 Wang AOT 侧绑定状态（`hardware_rt=false`）；iOS 原生 Swift 播放器另行使用 `BEMetalRtScene`。
- BPQ1 四档呈现缩放（不改 tick 与玩法）：iOS `Renderer.applyQuality` 调整 `MTKView.contentScaleFactor` 与 `preferredFramesPerSecond`；Android `PlayerActivity.applyQuality` 调用 `SurfaceView.getHolder().setFixedSize` 缩放绘制分辨率，失败时回滚。

## 2026-12-26 Metal 硬件 GI 与 BlueStacks Air

- `tools/ios/GiRayQuery.metal`：`giProbe(instance_acceleration_structure tlas [[buffer(0)]], constant RtParams &params [[buffer(1)]], device float4 *current [[buffer(2)]], uint gid)`；80 字节 `RtParams` 与 `web/rt_accel.mjs` `packParams` 同布局（`pad0` 作实例可见性掩码）。`-std=macos-metal2.4` 编译，经 Metal `intersection_query<instancing, triangle_data>` 在 Apple M4 实跑。
- `BEMetalRtScene` 实例矩阵按 `MTLPackedFloat4x3` 48 字节（4 列 × 3 float）写入 12 个 float，不得写 16 个 float，否则覆盖 `options/mask/intersectionFunctionTableOffset/accelerationStructureIndex`。
- macOS Android 调试设备：`127.0.0.1:6610`（BlueStacks Air `Baklava64_u1`，`SM-S928B` / Android 16），由 `tools/android/bluestacks-device.ps1` 解析。

## 2026-12-26 可选框架包：DialogueManager 与 XR

- **blackengine.dialogue/1**（`packages/BlackEngine-DialogueManager`）：可选纯 Wang 对白管理器，核心 `src/Lib.wang` 无包依赖；`ParseScript`、`EncodeScript`、`Validate`、`New`、`Start`、`Step(dt_seconds)`、`Advance`、`Choose`、`CompleteTyping`、`SetAuto`、`SetLocale`、`SpeakerName`、`VisibleText`、`VisibleChoices`、`EvalCondition`、`SetVar/GetVar/SetFlag/GetFlag/HasSeen/RecordSeen`、`DrainEvents`、`DrainCommands`、`Snapshot/Restore`；`bridge/src/StoryBridge.wang` 为独立可选桥接（`FromStoryMarkdown`、`StartStory`、`ToDialogBox`），准确锁定 Core、Story、Dialog 与传递 WangJson；旧 15 VM + 15 native 仅为历史记录。当前核心原11×3与桥接候选原4×3各自通过，`tools/test-dialogue-manager.ps1` 严格分包验证、不豁免上游。
- **xr/1** 与 **xr-snapshot/1**（`packages/BlackEngine-XR`）：可选纯 Wang XR Q16 会话抽象，无 FFI、无自动能力选择；`Session` 状态机、`Step(dt_ticks)`、`Start`/`StartWithCaps`、`Pause`/`Resume`/`Stop`、`AddPlane`/`HitTest`、`AddAnchor`/`UpdateAnchor`/`RemoveAnchor`、`SetController`/`ControllerAt`、`EyeViews`、`Snapshot`/`Restore`、`FrameHash`，以及 `PlatformBridge` 的 `CapsFromJson`/`CapsToJson`/`DecodeFrame`/`EncodeFrame`/`CheckEnvelope`。缺失能力显式返回 `platform: feature <name> not available`。`CapsAr()` / `CapsVr()` / `CapsMr()` 为显式 AR / VR / MR 能力档位（AR 不自动推断，VR 不含 passthrough/planeDetection，MR 全开）；`tools/test-xr.ps1` 17 VM + 17 native；ARKit / ARCore / WebXR / visionOS 设备未验证。
- XR 帧中载荷需具备发送方声明的能力与接收会话的能力。平面和锚点到期 tick 须晚于帧 tick。拒绝时保留 tick、位姿、置信度与对象列表，仅记录错误。`Restore` 拒绝普通帧。`HitTest` 在缩放射线前排除超出有限平面范围的参数，避免定点运算溢出。
- `MAX_TIMELINE_TICK` 与 XR wire 上限一致。启动、步进或对象有效期越界时拒绝写入，诊断计数达到同一上限时不再增长。`Restore` 要求启动截止与会话状态一致，追踪列表只在运行或暂停的快照中允许非空。
## 桌面呈现节拍

- `src/runtime/PresentationClock.wang` 的 `New(hz,nowMs)`、`SetRate(hz,nowMs)`、`Ready(nowMs)`、`Presented(nowMs)` 和 `DelayMs(nowMs)` 接收同一单调毫秒时钟。已知屏幕频率按累计时间计算下一显示时隙，跳过漏掉的时隙。频率未知时由宿主呈现。玩法固定 tick 和回放独立推进。
- `src/platform/DisplayTiming.wang` 的 `CocoaRefresh(window)` 读取当前 NSWindow 的屏幕刷新上限，`WindowsRefresh(window)` 读取窗口所在显示器的当前模式频率，`X11Refresh(display,root)` 读取该 XRandR 屏幕的标称频率。无有效值时返回 `0` 或系统默认值，由呈现时钟视为未知。
- Editor 以实际窗口客户区布局和绘制。`--smoke` 单独使用 60 Hz 和既定客户区，交互窗口从宿主读取刷新信息，可随监视器变更更新。`Workspace.TickDisplay(state,ui,check,displayFrame)` 在呈现时隙采样 Spine 播放和检查器转台，输入、同步和其他各自计时的预览持续处理。`Workspace.Tick` 为原调用方保留一次采样。

## 2026-12-26 微信小游戏 iOS Metal 桥接后端

- `minigame/package.mjs`：`platform==='wechat'` 允许的 `backend` 集合为 `auto|webgl2|metal`；`metal` 包同时携带 `metal.js` 与 `webgl2.js`（供链路回退），不静默替代显式 `metal` 请求。
- `minigame/runtime/metal.js`：`createMetalRenderer` 要求桥提供 `createLibrary/createRenderPipeline/createBuffer/createTexture/createSampler`，上传 512×512×4 RGBA atlas 并绑定片段纹理/采样器；缺纹理接口、非法 atlas 或启用 `volume` 后处理时显式抛错。MSL 以 `-std=ios-metal1.2` 编译 iOS metallib。

## 2026-12-26 小游戏多级回退契约（区别于单后端平台）

- `minigame/runtime/backend_policy.js`：`probeWeChatHostAsync(wx,canvas,want)` 与 `selectBackend({platform,os,requested,capabilities})`；微信 iOS `auto` 链 `metal → webgpu → webgl2`，非 iOS 微信 `auto` 链 `webgpu → webgl2`，抖音仅 `webgpu`。`platform='devtools'` 不调用 `wx.getGPU()`；显式 `metal` 在 devtools/unknown 上回退并记录 `native Metal bridge requires WeChat iOS`，在 Android 上显式报错。
- `runtime.start` 按 `selection.chain` 顺序尝试，探测/启动失败原因合并进 `stats().fallbackReason`；不再从 Metal 失败直接跳 WebGL2。其它平台仍保持单显式后端、不支持即报错语义。

### Live2D 游戏接口

- Android、iOS 的游戏脚本显式导入 `live2d`，由 `Session.avatar: live2d.Controller` 持有 `live2d.Actor()`。宿主在同一 Wang 会话首帧调用 `project_live2d(session,setup,ticks)`，传入 `be.live2d-game/1`。以后由 `project_frame` 同步推进，宿主读取 `avatar.packet`。返回浮点数组依次为可见性、中心 x、中心 y、缩放、透明度、弧度、模型参数、部件透明度。
- `ReadPhysics(text)` 读取 physics3。用 `Bind(id,min,default,max)` 指定范围，`Step(state)` 前进 1/60 秒，`Reset()` 复位。Controller 同步处理动作、表情、参数覆盖与物理，零步不推进摆链。
- 移动资源 `live2d.belive` 以 BLD1 开头，小端 u32 依次给出纹理数、MOC3 字节数和帧数组长度，接着是 MOC3 和各纹理的 u32 宽高及 RGBA8 像素。仅在显式启用并绑定控制器时打包，随附 Purism Core 许可。

### Live2D 场景与移动端构建 0.4.10

- `be live2d scene PROJECT MODEL [MODEL ...]` 生成 `be.live2d-scene/1` 选择清单与项目内可检查的 Wang 文件。使用 `avatar: liveScene.Scene` 作为会话字段。对象使用稳定的 GameObject 句柄，`Spawn(name,model,parent,world)` 和 `Destroy(handle)` 负责增删。通过 `objects.Get(handle)` 操作变换，`nodes.Get(Index(handle)).actor` 操作控制器。
- 多资源快照 BLS1 使用小端 u32 模型数，后接每个 BLD1 的 u32 长度及字节内容。多对象帧以 -10、实例数开头，逐个记录句柄、模型序号、标志、层、精灵插入位置、父行、XYZ 位置、缩放、弧度、参数包长度及参数包。尾部为间接光，宿主读取后移除。单控制器仍可读取 BLD1。
- macOS Full 仅保留平台运行库的版本及摘要。通过下载中心选装 Web、Android 与 iOS 组件时，校验归档和库文件，再放入用户缓存。`be player web|android|aab|ios PROJECT NEW_DIRECTORY` 使用原生 Wang 和对应平台工具构建。
- `Presenter(name,model,left,bottom,height)` 返回 UI 主播句柄。Node 提供 `Mouth`、`Voice`、`PCM16`、`BindMouth` 和 `BindExpression`。标志位 4 表示左下角锚点。
- `be live2d arena PROJECT` 是 Mac 单主播示例。可选参数包括 `--start live2d|spine`、`--voice PCM16.wav`、`--verify NEW_DIR`、`--export NEW_DIR`、`--frames N`、`--benchmark N`、`--cycle N`。Arcade2D.Presenter 同时只激活一个后端，Spine 4.3 原有模块函数签名不变。

### Spine 资产与主播

- 核心库 [BlackEngine-Spine2D](https://github.com/neko233-com/BlackEngine-Spine2D) 使用 git + wang.lock 固定提交。`prepare-spine` 解析并校验依赖，安装包与游戏工程通过本地副本使用 `spine2d.Rig`。`UpdateGpu(ticks)` 返回可用状态，`gpu.ready` 区分设备数据与同帧 CPU 网格。`SpineGL.Stage.Update` 为 Mac 选择路径。

- `tools/be.ps1 spine import|select|inspect|render|preview|arena PROJECT` 使用 `be.spine-scene/1` 的当前选择与 `be.spine-inspect/1` 的检查报告。图集页只允许相对路径，附属文件严格按图集选择。
- 游戏通过 `src/be/spine/Runtime.wang` 的 `LoadSelected()` 或 `Load(path,atlas)` 创建独立实例。Play、Wear、Skin、Slot、Expression、Mouth、Voice、PCM16 设置状态，Update(ticks) 以 60 Hz 固定步采样并复用 surfaces。
- Mac 主播保留一个左下角位置。`spine arena` 只需要 Spine 数据，`live2d arena` 支持两套数据切换。没有导入 Spine 时保留原来的内置骨骼角色。
- Spine 导入默认使用纯 Wang，保留 `--runtime portable` 别名。官方库仅供独立对照测试使用。inspect 返回 runtime、runtimeVersion、constraints 和 physics。Mac 角色通过 Track、Mix、Queue、Events、Target、ReleaseTarget、Physics、ResetPhysics、PhysicsTranslate、PhysicsRotate、Constraint、ReleaseConstraint 控制，Close 释放上下文。
