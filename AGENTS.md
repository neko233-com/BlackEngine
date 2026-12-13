# BlackEngine Editor

## 编辑器窗口与界面验收（强制）

- 移动端构建见 OpenSpec mobile-build-targets 和[操作指南](docs/desktop-review.md#移动端导出)。仅显式构建时运行相邻引擎的 tools/export-mobile.ps1。APK、AAB、iOS 分开记录；运行 pwsh -NoProfile -File tests/web_target.ps1 -Mobile 验证两个玩法工程六个产物并检查原图。源码包不等同于可安装 IPA。
- Web 构建见 OpenSpec browser-build-target、相邻引擎的 webgpu-post-volume。浏览器 WebGPU HTML 与小游戏是三个独立导出，路径按目标分别保存，不运行服务。集中运行 tests/web_target.ps1 与 tests/damage_ui.ps1 -TargetsOnly，在 1920×1080 检查本次导出和上次成功目录。
- Windows Post FX：先读两仓的 openspec/changes/windows-post-volume 和引擎 docs/windows-post-volume.md。参数在 Play / Build 时写入 Windows 玩家，不是 HDR 或实时热更。改动后整组运行引擎 tools/test-post-settings.ps1、tools/windows/test-post-volume.ps1（wgl 和 d3d12 各一次）及编辑器 tests/perf_ui.ps1（无参数验证缺省，-Post 验证效果与前台拖动，-PostCancel 验证按下和取消，不能代替前台拖动松手）。
- Performance Debugger：先读 openspec/changes/live-performance-debugger、docs/desktop-review.md 和引擎接口 §4.75。只从已挂载的本机 Windows 玩家读 BEP1。CPU 墙钟时间不能代替 GPU 时间；GPU 数据来自异步查询，按源帧号关联，缺测留空。批次回放见 openspec/changes/gpu-frame-inspection，必须检查实际玩家像素和退出后恢复。改动后集中运行 Wang 两端、tests/perf_ui.ps1 和两仓 strict，玩家协议另做带 -Controls -Performance 的传输验证（支持时间戳的机器加 -RequireGpu）。1920×1080 原尺寸查看带原生子窗口的 *-editor.png，不把工作区后缓冲当玩家画面。

- 编辑器最小设计尺寸 **1920×1080**（物理像素），默认最大化。按 1 个 Scene + 1 个 Game 的 2 by 3 布局设计。常用功能、工具条、Inspector、Project、构建与弹窗先在 Full HD 逐项检查可读性、点击范围、遮挡与键盘操作，再验 2560×1440 / 4K。
- 主窗口还原时优先保证 1920×1080 客户区；屏幕工作区不足时按系统可用范围最大化使用，扣除标题栏、边框、任务栏，不缩放整套 UI，不把窗口挤出显示器。游戏预览和设备分辨率不受编辑器最小尺寸限制。
- 新增正向 GUI 验收使用 1920×1080 或更大的原生窗口，保留实际像素尺寸的原始读回和操作结果。小窗口只可作边界/负向测试，不能用缩小窗口、缩图、紧凑布局或局部裁图替代标准尺寸验收。旧探针迁移时遵守同一规则。

- 安装与修复前必须确认所有 BlackEngine-Editor 进程已经正常退出。直接安装遇到进程时拒绝；用授权更新脚本重新核验进程与包，禁止强杀、自动保存或通过重启管理器重开旧版。更新后核对唯一进程、工程、最大化状态和实际文件 SHA-256；仅打包不算安装。验包脚本默认不启动窗口，前台像素验收另行授权。
- Windows 本机更新：用户已长期授权本机 Editor 在更新时正常退出已有实例并安装新版。整批功能落地后集中测试、统一修复并复验，不逐个小改动重跑。整组验证通过、执行 build.ps1、tools/pack-editor.ps1 和 tests/toolbar_package.ps1 后执行 `pwsh -NoProfile -File tools/update-local-editor.ps1 -Authorized -Proof <本次打包输出的proof目录>`。已有普通本机 Play 且获准随旧 Editor 一同正常退出时加 `-AllowStopPlay`。需要已注册的本机工程、引擎及快捷方式完全匹配；遇到未保存、未知任务或多实例，停止更新并报告，不发送强制关闭或替用户保存。
- 桌面发行 EXE 必须为原生 x64 WindowsGui。构建、MSI 源码复编和工具栏验包共用 tools/native-editor.ps1，不直接替换安装文件。验证真实窗口用 verify-maximized.ps1，不靠隐藏控制台的启动参数。

- 按用户要求并行实现可独立开发的任务，整片大功能完成后再集中执行验证，不逐个小改动跑测试。大功能交付时构建并打包本机最新版；安装前确认新包验证通过，正常退出本机旧 Editor，有未保存状态不强杀，升级后用原工程最大化打开并常驻。不要提交、发布或改动工程源码。测试只在临时工程中运行。
- 日常默认 **1 Scene + 1 Game**，2 by 3 工作区；用户要求保留可选 F6 双开，但普通验收不跑双开。Game 画幅见 `openspec/changes/game-viewport-profiles`。集中验证：Wang 双端套件，串行 `pwsh -NoProfile -File tests/layout_ui.ps1 -WaitForForeground`（create 和 locked 两次需激活当次临时 Layout QA 窗口，-DockOnly 仅验证页签，不能代替拖拽）、`pwsh -NoProfile -File verify-solo.ps1 -Split`、`pwsh -NoProfile -File verify-solo.ps1 -Aspects`。验证原生窗口和玩家像素，不能只截编辑器后缓冲。画幅和镜头不改工程、档案或时钟。文案优先短的动词和对象，保留关键警告。

- Scene 移动手柄：先读 `openspec/changes/scene-move-handles` 和[操作说明](docs/desktop-review.md#移动手柄)。绘制和拾取共用投影，Local 取活动物体世界 yaw，保存只写父级相对值。plane_handles、move_handles、scene 双端测试后串行跑 `pwsh -NoProfile -File tests/move_ui.ps1 -Players`、snapping_ui、grid、perspective、multiselect、parent_ui，再用 `node tests/component_web.mjs <本次证据目录> --move` 检查 WebGPU。打包不等于安装。

- 3D Game 主相机、取景框和 Align to Scene 见 OpenSpec authored-game-camera。修改投影、场景撤销或 Game 工具条后，整组运行 tests/shot_ui.ps1，核对新烘焙 BE2 与实际 GPU 像素，不能把分槽预览当成运行时坐标。
- 飘字 Tween 见 OpenSpec damage-tween。只用 wang.toml 中 motion 依赖预览，禁止 Inspector 执行工程脚本。MSI 同时打入该包 manifest 与 src/lib.wang，复验 tests/damage_storage.ps1、tests/damage_ui.ps1 -TargetsOnly -Arcade、重建与安装校验。
- 静态材质预览见 OpenSpec scene-material-preview 和独立 wang-gui 的 mesh-shader。Scene 与停止播放的 Game 共用贴图，ID、轮廓、显隐及 Gizmos 切换不能写入项目或污染 Game。GL 资源在窗口上下文内创建及释放。下列材质验收还要核对 changed-pixels.json 的 Scene/Game 顶面与侧面误差、坏图清除、外部恢复和单选轮廓；同步运行 tests/scene_mask_gpu.ps1，修改 GL 接口时加跑 wang-gui 的 tests/mesh_shader_hwnd.wang。
- 材质见 OpenSpec material-inspector 和 docs/desktop-review.md「3D 材质」。不要将缺省值物化到所有对象，不以 Project 排序替代主包解析，不在每次绘制解码。更改后先集中跑 Wang 双端、tests/material_ui.ps1 -Players、node tests/component_web.mjs <本轮目录> --material，并检查控件和玩家原图。组件键盘菜单用 workspace.poll，改动时复验同级 wang-gui 的 keyboard-context-commands 和 tests/component_ui.ps1；前台拖拽测试失焦不得跳过捕获校验。
- Inspector 组件值：先读 `openspec/changes/inspector-component-actions` 与[操作说明](docs/desktop-review.md#inspector-组件操作)。源节点局部值是唯一依据；严禁复制显示偏移或世界坐标。更新 component_values / component_menu 时跑同名测试双端，再串行跑 `pwsh -NoProfile -File tests/component_ui.ps1 -Players`、inspector-search、multiselect、parent_ui。用 `node tests/component_web.mjs <本次证据目录>` 复验实际 WebGPU（Edge、playwright-core）。四端导出不等于安装；不得接管用户会话。

- 手柄映射：先读 `openspec/changes/project-controller-panel`、[改键与复验](docs/gamepad.md) 和引擎 tools/gamepad-map.ps1。独立文件、独立历史，禁止复用 Player 保存或场景撤销。打开不执行项目脚本。不改变 Start + Select 或将改键描述为热更。pad_data、pad_editor 双端测试后跑 pad_storage，串行跑 pad_ui 两模板，再从各自新工程跑 pad_players，安装另验。
- 节点启用：先读两仓 `openspec/changes/scene-active-state` 与 [启用与停用](docs/desktop-review.md#启用与停用)。仅保存可选布尔 active；activeInHierarchy 在 source.resolve 计算，不能从缓存写回。不能用眼睛掩码替代。宿主轮询走 workspace.poll，普通 gui.poll 不接收 Shift+Alt+A。运行 active_structure / active_geometry / active_view 双端，串行跑 `pwsh -NoProfile -File tests/active_ui.ps1 -Players`、multiselect、hierarchy_context、toolbar_groups。引擎侧运行 `pwsh -NoProfile -File tools/test-scene-active.ps1 -WebGPU`。玩家安装另用唯一标记工程验收。

- 空物体：先读 `openspec/changes/scene-empty-transforms`、BlackEngine 的 [空物体协议](../BlackEngine/docs/players.md#空物体)。`mesh:"empty"` 仅变换，没有材质、几何、拾取面或隐式自转。不要缓存成 GLB。显隐/禁拾使用 ancestry.visibility_ids，属性编辑和剪贴板选择不随之膨胀。跑 empty_structure、empty_view 测试双端；串行跑 `pwsh -NoProfile -File tests/empty_ui.ps1 -Players`、hierarchy_context、scene_visibility、visibility_matrix。GPU 参数组合数不等于端到端测试数。

- 子树剪贴板：先读 `openspec/changes/hierarchy-branch-clipboard` 和 [层级与对象](docs/desktop-review.md#层级与对象)。复制捕获已验证 SceneNode 及世界姿态，剪切只暂存当前版本选区；Ctrl+Shift+V 保留局部，World 命令与拖动换父共用 attach_pose。不要用只处理独立根对象的 copy_rows/paste_rows 取代分支入口。运行 branch_structure、branch_clipboard、parent_data、toolbar 双端，串行跑 `pwsh -NoProfile -File tests/branch_ui.ps1 -Players` 和下述层级回归。实装仅用带 .editor-disposable 标记且 ID 唯一的新建 QA 工程，不替换用户常驻实例。

- 父子变换：先读 `openspec/changes/scene-parent-transforms`、[操作指南](docs/desktop-review.md#层级与对象) 与 BlackEngine 接口 §4.71。source.wang 保留局部文本，ancestry.wang 在槽位排布前绑定世界变换。禁止将显示槽位偏移写回。行中央换父、场景头脱离、边缘只移动同级子树；折叠后的可见序号不是文档序号。先跑 parent_data、ancestry、parent_snap 双端，再串行执行 `pwsh -NoProfile -File tests/parent_ui.ps1 -Players`、row_edit_ui、multiselect、snapping_ui。配套引擎需跑 tools/test-scene-parents.ps1 -WebExport。四端包回读和设备安装分别记录。

- 同级拖动、剪切、复制见 `openspec/changes/hierarchy-reorder-clipboard` 和 [层级与对象](docs/desktop-review.md#层级与对象)。基于文档原始 gap 和稳定 ID，移动不分配新 ID，改序不能重写 Transform。对象剪贴板不读系统文本；Ctrl+X 只暂存，场景变更即取消。行捕获期间不得同步替换源文档。先跑 tests/row_edits.test.wang、row_drag.test.wang、toolbar.test.wang 双端，再串行跑 tests/row_edit_ui.ps1 -Players 及 -Sprites（两条命令）、multiselect、hierarchy_context、marquee_ui、snapping_ui。定向输入按下后须向同一测试 HWND 发对应释放消息。不可接管或关闭用户常驻窗口。

- 联机暂停见 `openspec/changes/linked-tick-debugger`。只对 P1 发共同控制命令，两个玩家确认同一 tick 后再分别读回姿态和粒子摘要；不对联机席位发送独立暂停，不重试结果未知的单步。跑 tests/linked_debug.test.wang 双端，并按 docs/desktop-review.md 串行执行 verify-network-duo.ps1（两模式、-Sprites、-LongHold、-Particles）及独立 verify-solo / verify-duo。17841 必须空闲，不能接管其它服务。工作区与两个子窗口分别取证。

- Scene 吸附见 `openspec/changes/scene-transform-snapping`。Ctrl 拖动基于按下时的源变换计算，组拖保留间距，Push 各对象独立对齐，不得烘焙显示槽位偏移。设置仅本次会话有效。跑 tests/snapping.test.wang、tests/snapping_handles.test.wang、tests/snap_panel.test.wang 双端；窗口串行跑 `pwsh -NoProfile -File tests/snapping_ui.ps1 -Players`、tests/grid.ps1、tests/perspective.ps1、多选及显隐回归。改 tests/authored-players.ps1 还要跑 tests/hierarchy_context.ps1 -Players；产物回读不等于实装。

- 层级上下文见 `openspec/changes/hierarchy-context-authoring`。F2 只对单选打开行内名称，Inspector 仍走直接字段编辑，右键未选行改为单选，组内保留活动 ID。创建类型只允许现有网格。改动后跑 tests/structure.test.wang、tests/toolbar.test.wang 双端，串行执行 tests/hierarchy_context.ps1、tests/multiselect.ps1、verify-authoring.ps1 和下述工具栏验证。

- 项目工具栏见 [分组约定](docs/toolbar.md) 与 openspec/changes/project-toolbar-dropdowns，配套引擎 register-toolbar-dropdowns 和 wang-gui hover-samples。示例只随 MSI 的 Sources 分发，不放进新建工程。改动后跑 tests/toolbar.test.wang 双端，串行跑 tests/toolbar.ps1、tests/toolbar_groups.ps1、verify-review.ps1；更新安装包时检查四份示例文件的摘要与布局。禁止在项目打开、菜单展开或清单变更时执行项目代码。

- Code Live 的本地框架测试见 `openspec/changes/framework-code-live`。串行跑 `pwsh -NoProfile -File tests/framework_code_live.ps1` 和同一命令加 `-Baseline`。只在获授权的测试工程中启动；查看 Console 的 code-accepted 和同一玩家 PID，不能用 code-ready 替代。框架是项目副本，不属于 Editor。

- 工作区布局见 `openspec/changes/scene-workspace-layout`。仅用户本地 BEL1，按原始窗口尺寸缩放；保持 Editor 和双玩家 HWND 共用约束。分隔条依赖 wang-gui 的 `resize_zone` 与 `drag_samples`。写入时在同一锁内比较旧值并原子替换。运行 `pwsh -NoProfile -File tests/layout_storage.ps1`、`tests/layout_ui.ps1`、`tests/scene_storage.ps1`、`tests/journal.ps1`；窗口测试与 `verify-solo.ps1`、`verify-duo.ps1 -GraphicsBackend wgl` 和 `verify-duo.ps1 -GraphicsBackend d3d12` 串行运行。玩家 GPU 读回与父窗口截图分开报告。
- 多选见 `openspec/changes/scene-multiselect`。选择按稳定字符串 ID，范围按过滤行，显示坐标不可回写角色偏移。修改手柄或 Inspector 时核对单次文档提交、混合值和撤销分支。执行 `pwsh -NoProfile -File tests/multiselect.ps1`、`verify-authoring.ps1`、`tests/inspector-search.ps1` 及下述显隐回归。点选、键盘、框选与变换脚本向测试窗口 HWND 定向发送消息，不等同于手动拖动物理鼠标。
- 框选与穿透见 `openspec/changes/scene-region-selection`。依赖 wang-gui 的 `gui.drag_samples`，仅在捕获手柄或选框期间启用，按释放消息的有符号客户区坐标提交。串行执行 `pwsh -NoProfile -File tests/marquee_ui.ps1`、`pwsh -NoProfile -File tests/pierce_ui.ps1` 和 `pwsh -NoProfile -File tests/rect_gpu.ps1`；窗口验证需要前台焦点。

- Scene 显隐见 `openspec/changes/scene-visibility`，使用用户本地稳定 ID，绝不写入工程、参与玩法或打包。执行 `pwsh -NoProfile -File tests/scene_visibility.ps1`（窗口输入及重启）、`tests/scene_mask_gpu.ps1`（重叠几何及 GLB）、`tests/scene_storage.ps1`（存储隔离）和 `tests/visibility_matrix.ps1`（双投影 GPU 拾取）。矩阵按唯一输入计数，不能将每次读回算作独立功能、安装或端到端 UI 用例。

Windows x64 Wang AOT · wang-gui，命令只用 pwsh 7。先读 openspec/changes/desktop-editor 与相邻 BlackEngine 的 official-templates 约定。改协议先协调引擎和 Hub；本仓不得改动其他仓。按已授权的独立分支分阶段提交和推送，通过 PR 合入 main；禁止混入构建目录、用户工程、凭据或跨仓源码。未获授权不新建远端或发布。

- 打开工程绝不构建、执行源码或按工程声明搜索 SDK；只有用户显式触发才启动可信引擎的固定脚本，逐个传参。
- 场景与游戏设置编辑目标为 game.settings.json 和 assets/main.scene；仅未声明 scene 且无 main.scene 的旧工程沿用 assets/game.scene.json。Scene 投影与漫游见 openspec/changes/perspective-scene，修改后运行 tests/perspective.ps1、tests/grid.ps1 和 verify-authoring.ps1。按稳定 ID，保存前检查原始字节 SHA-256，外部冲突保留本地草稿和磁盘内容。保留撤销与重做。
- 入口在 README。运行 pwsh -NoProfile -File build.ps1、测试脚本和 openspec validate --all --strict --no-interactive。使用临时副本做写入测试。场景几何视图、录制帧和原生实际运行必须分别说明。
- GLB 模型见 openspec/changes/static-models；带 src/gameplay.wang 的工程见 openspec/changes/project-gameplay。不要执行工程代码推断初始槽位；只为显示分开各 actor，不把偏移写进源码。使用 pwsh -NoProfile -File verify-gameplay.ps1 -Live 验证 Play 和 Live 的独立 Windows 窗口。
- demo2d + gameplay 见 openspec/changes/sprite-gameplay。BE2 仅供工具，检查器显示的工具节点不参与 2D 游戏绘制。仅在一次性副本执行 pwsh -NoProfile -File verify-gameplay.ps1 -Sprites -Live，不能改用户的图或贴图。
- 项目身份见 openspec/changes/project-identity。`player.settings.json` 仅限读取与 `--inspect player`，不得纳入文档保存、补丁、撤销或自动初始化。身份无效不妨碍打开旧工程，但阻止 GPU 项目的构建与运行。用 `pwsh -NoProfile -File verify-identity.ps1` 在临时模板副本检查，包括链接拒绝和 GPU 截图。

- GPU 工程 Live 设置见 openspec/changes/live-game-settings。speed 和 palette 可一起修改后保存。显示已提交值读取完整 committed 行，不得从草稿预判。改动后跑 verify-gameplay.ps1 -Sprites -Live 和 verify-gameplay.ps1 -Live。

- 玩法代码开发预览见 openspec/changes/native-gameplay-reload。单人 Play 见 quiet-play-reload：首次确认信任当前项目后默认监听代码及资源，关闭工程清除授权，不常驻显示；独立 CodeLive 仍须逐次确认；普通 Live、打开工程和 Agent 检查不得隐式开启。仅使用一次性副本运行 pwsh -NoProfile -File verify-gameplay.ps1 -CodeLive，2D 加 -Sprites。不要在发行版编辑器中写入用户源码。

## Agent 协作与交付

可独立任务必须并行派发子 Agent，先明确独占路径、输入输出与验收证据，公共接口先协商。每次获授权 push **之前**，主 Agent 汇总本仓及关联仓的 AGENTS.md、OpenSpec、README、测试入口与未验证边界；核对相对路径、版本、依赖方向、失败恢复和运行证据，清除失效指令、重复上下文与敏感信息。仅描述实测能力；没有授权不执行提交、打标签或推送。

版本 0.1.0，后续先小版本。纯 Wang + wang-gui，Unity 用户熟悉的深色 Scene/Game 工作区；默认英文，手动切换中文，不读取系统语言。安装后本机启动保持常驻，游戏只在明确授权后运行。安装物应附匹配版本源码和校验清单，允许 Agent 只读查阅；有已发布的真实 vX.Y.Z 标签时才引用。不用同名旧包替代。双开见 openspec/changes/dual-game-views。

新增编辑边界（覆盖仅两种文档的旧限制）：经用户明确 Apply 可写 assets/ 下所选 PNG 的 .sprite.json 旁车，绝不覆盖源图；先检查冲突并原子替换。项目 Editor/ 下的业务工具注册与执行需分别人工确认，打开工程只读有界 toolbar.beui。工具栏、Console 和图片导入交互优先人类审阅。

字体与 Project 交付检查：见 docs/desktop-review.md。Editor 自绘区只用相邻 wang-gui/fonts/private 的两种私有字族，应用只打包 TTF 和对应 OFL，不在系统全局安装字体。切换后在英文 UI 复核字形裁剪和目录列；文件与目录显示逻辑字节，不能把无法完整统计当成空目录。改动后跑 tests/browser.ps1、verify-review.ps1、verify-solo.ps1，并确认安装版 release.json 和实际文件哈希一致。

交互基线：Windows 默认最大化（系统可还原），Shift+Space 切换视图放大。Project 内容单击只选择，双击或 Enter 打开；不要在选中时读取内容。相机导航不重建层级树，网格按当前投影视口求范围。新工程读 assets/main.scene，不改写旧工程。业务按钮必须由项目 Editor 代码显式注册，默认不装样例，不自动运行。复验命令见 README 桌面交互回归；更新安装版时要复核实际快捷方式、私有字体与最大化。
- 粒子预览仅静态引用同级 BlackEngine/packages/player-emitter，不加载工程代码。改动后跑 tests/particle_preview.test.wang（解释器及 --native）、tests/particles.ps1 和 tools/pack-editor.ps1 的源码复建。MSI 内 Sources/BlackEngine 的粒子依赖仅含该包清单、player_emitter.wang 和 vfx.wang。
- Spine 资源预览见 docs/desktop-review.md。仅显式操作加载，使用同级 BlackEngine/packages/spine43 的 bounded_load，禁止回退到历史绝对姿态入口。MSI 另收录该包清单、src/lib/spine43.wang 和 src/core/{bmath,image,png}.wang，不复制其他引擎或用户项目。变更时跑 rig_panel、rig_stage 双后端、pwsh -NoProfile -File tests/rig_ui.ps1（默认与 -Mesh）、MSI 源码复建；真实前台拖动用 -Drag 单独记录。
- Live 粒子见 openspec/changes/live-particle-inspector。仅 Live / 已授权 CodeLive 放开任务锁，提交状态只认完整 committed 行。执行 pwsh -NoProfile -File tests/particles.ps1 -Live 验证同 PID、BPK4 资源复用和玩家像素。不得把检查器预览等同于玩家画面。

- 项目飘字见 `openspec/changes/damage-prefab-inspector`、`damage-prefab-data` 和 [操作与验证](docs/desktop-review.md#伤害飘字与小游戏)。构建只从独立 staging 生成绑定，不能覆写用户脚本。Demo2D 的 Arcade 用 BlackEngine/tools/new-damage-game.ps1 -Arcade 生成，不能偷偷替换模板 gitlink。
- 微信/抖音小游戏只允许原生 WebGPU，禁止 WebGL 或 WebView 降级。独立目标见 `openspec/changes/desktop-mini-game-targets`。仅从明确的 Build 触发引擎 tools/mini-game.ps1，不允许从项目打开或切换平台时执行代码。无 App ID 不发布，导出、模拟宿主、开发者工具模拟器、真机、发布须分别记录。

## 默认无窗口验证（优先于上文各专项复验及本机更新流程）

- **Editor UI 验收只测 English（英文）版本**。分辨率、布局、交互和截图矩阵不重复跑中文或其他语言。涉及运行时切换语言时，按需在一个分辨率验证一次动态切换即可，不再复跑整套用例。此规则不改变用户的语言偏好、字体或工程内 Unicode 名称。
- 无窗口交互回放：`pwsh -NoProfile -File tools/verify-ui-headless.ps1 -Matrix -Render`。默认只输出 JSON 和本地证据，不打开窗口。

- 用户要求后台或未明确授权前台时，只运行经审查的非交互检查。默认 `pwsh -NoProfile -File tools/verify-headless.ps1`，全量纯单元用 `-Full`。先看一行 JSON，失败再按需读相关日志末尾；不回显整份日志或图片。参见 [无窗口验证](docs/headless.md)。
- 不启动窗口探针、Editor、玩家、浏览器、安装程序或设备，不改常驻进程、桌面焦点、鼠标、剪贴板或用户工程。先建窗口再隐藏、最小化、后台任务、`-TargetsOnly`、`-SceneOnly` 等均不算 headless。没有 GUI 证据就标“未验证”，不得把无窗口测试当成像素或手动拖拽验收。
- 只有用户明确要求且另行授权前台时才安排窗口测试。文档列出的九个交互探针须由用户本人在交互终端添加 `-AllowForeground` 并逐次确认；不得代输、注入输入、伪造环境或直接绕过入口运行二进制。授权前台不等于允许安装、退出已有实例、发布或改真实工程。
