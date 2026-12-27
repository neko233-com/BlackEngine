# Project / 项目：只读资源浏览器

根目录下的 `PM/` 与 `assets/` 同级。`PM/` 内容及 `assets/` 内以 `_` 开头的文件或子目录标记为 `REF`，从目录容量和资源库索引排除。参考 PNG 双击直接进入图片预览。选中图片后可在 [PM 工作台](../README.md#pm-工作台与设计参考图)中关联任务或固定到工作区。

每个目录下先列文件夹，再列文件。名称排序忽略大小写，连续数字按数值比较，如 `Set2` 排在 `Set10` 前。展开的子目录紧跟在父目录后。列表与网格共享排序，搜索结果也会将目录排在文件前。分批加载不会把当前选择转到其他文件。

单栏树的连线表示父子关系，展开目录显示直接子项数。底部显示当前列表的目录和文件数，选择后显示相对路径。可用 F 定位。

2 by 3 默认显示单栏 Project 树。Ctrl+F 搜索未展开的支持目录，词之间取交集，多项类型取并集，例如 `hero t:Texture t:Mesh`；类型按扩展名识别。扫描分帧，限 2048 个目录、32768 项及 131072 步，超限并非完整结果。按 F 定位所选结果，Space 显式查看支持的图片。

切换为双栏 Project 后，初始显示 assets；左侧 Project 根、assets、src、Editor 和当前分支可直接跳转。单击文件夹不进入，单击代码不展开。可见图片和纹理可显示缩略图，单击只选中，按 Space 在右侧 Inspector 预览，Scene / Game 不切换。按系统双击间隔和位置连续单击同一行，或按 Enter 才会打开。路径中的 Project 根和各级目录可以直接点击。↑ 按钮或 Backspace 返回上层并重新选中原目录；↻ 重新读取当前目录，保留仍存在的选中路径、查询和滚动位置。根仅列三个受支持的目录和 `blackengine.project.json`、`game.settings.json`、`gamepad.settings.json`、`keyboard.settings.json`、`player.settings.json`、`wang.toml`。

可选的 `gamepad.settings.json` 和 `keyboard.settings.json` 分别是项目手柄和[键盘映射](keyboard.md)文件。单击仅选中，不显示内容；双击或按 Enter 可只读预览。修改映射后需重新构建玩家。

- 在 Project 结果列表中按 ↑/↓、Home/End、Page Up/Page Down 移动选择。移动光标不立即导入 PNG 或预览代码，按 Enter 才激活。选中行用蓝底标记；焦点移出后保留灰色选择，不再接收输入。
- 点击搜索框或按 Ctrl+F 在原处过滤当前目录。已有查询时 Ctrl+F 全选，支持 Ctrl+A、Ctrl+V、退格和 Delete。左右键与 Home/End 移动光标，按住 Shift 扩展选区。单击定位或拖动选择，Esc、尺寸变化或失去捕获时取消拖选。Ctrl+Z 和 Ctrl+Y 只修改当前搜索的历史。Tab 或上下键切换到结果列表。输入最多 64 个 Unicode 标量，不接收多行或制表符。Esc 先清除过滤并退出搜索；没有过滤时关闭预览或取消选择。目录、匹配行和预览区可独立滚动。搜索不扫描磁盘。每次进入或刷新最多检查一层 4096 个原始目录项，超过时路径尾标记 …；隐藏、系统、点开头和重解析项目不显示。目录最多 16 层，项目相对路径最多 240 个字符。
- 双击 assets 下的非参考 PNG 或选中后按 Enter，先校验单链接文件、尺寸、签名及 IHDR。限制 16 MiB、单边 8192、总像素 16,777,216。只把相对路径交回导入器，实际解码与旁车验证由导入器完成；浏览器不修改原图或写入设置。
- `.wang`、`.json` 和 `.toml` 仅在双击或 Enter 激活后显示只读预览，不执行脚本。最大 64 KiB，要求 UTF-8，忽略语法和文件关联，只显示前 2048 行，每行按可见宽度裁剪且不超过 240 字符。窄窗口预览替换文件列，点 × 返回。其他类型仅显示名称与大小。
- 按目录快照展示，文件替换或链接变化后可能仍显示旧文件名。双击或 Enter 激活时再固定父目录并检查文件句柄、类型、链接数、大小；不符时不返回路径，刷新后重试。导入器必须在真正读写前自行复核路径。此处不构成对恶意并发文件系统变动的安全沙箱。

## 资源图标

列表和网格按文件名后缀显示同一套图标，不区分大小写。场景 `.scene` 是青绿色场记板，预制体 `.prefab` 是蓝色立方体，普通 `.json` 是金色大括号，`.fbx` 是橙色三角网格。网格空间足够时，图标下另标格式，例如 GLB、OBJ、WAV。可预览的图片和纹理加载成功后用实际缩略图替代图标。

- 先识别复合后缀，例如 `.scene.json`、`.prefab.json`、`.graph.json`、`.settings.json`、`.audio.json`、`.texture.json`、`.layers.json`、`.sprite.json`、`.spine.json`。例如 `night.scene.json` 用场景图标，`devices.json` 仍用普通 JSON 图标。
- 其他常用格式按模型、材质、着色器、精灵图集、分层图像、纹理、矢量图、音频、视频、动画、骨骼、字体、界面、代码、表格、资源包等类别显示。未知类型使用普通文件图标。
- 图标只表示文件名提示，不读取或执行文件来推断类型，也不代表格式可导入、可执行或已验证。双击和 Enter 仍按原有规则处理。

## 图片与纹理

- 在搜索框左侧选列表、网格或大图，或把指针放在文件区按 Ctrl + 滚轮。网格用方向键移动；单击或移动到图片后按 Space 在 Inspector 查看像素预览。坏图、权限不足或超限时不会用前一张图代替。
- RGB 按透明度合成，R/G/B/A 单独以不透明灰度显示。可以切换棋盘、深浅底色以及点采样 / 双线性。滚轮以鼠标为中心缩放，或用 − / +，百分数相对适应窗口（100%–1600%），不是源像素比例。放大窗口中方向键平移，Esc 返回。复制路径取得工程相对路径。
- PNG、JPG/JPEG、BMP、GIF 首帧、ICO 最大图标帧（PNG 或常见 DIB）：文件上限 16 MiB。静态 SVG 使用 Windows Direct2D 原生栅格化，限制 256 KiB、4096 个标签和 32 层；支持 UTF-8、基础图形、路径、分组和局部渐变。需要可解析的尺寸或 viewBox。拒绝脚本、事件、外部引用、实体及不支持的元素。不保证任意 SVG 或完整 CSS。以上图像单边最多 8192，像素总数最多 16,777,216。
- `.texture.json`：直接读取 `be.texture/1` 的 RRGGBBAA 调色板和等宽行，限 64 KiB、直接可见 ASCII 键；双击仍能看只读 JSON。已烘焙 `.betex`：BTX1 单图、BTX2 仅首层；单边最多 2048、整组最多 4194304 纹素（16 MiB + 12 字节头）。不跟随 `.layers.json` 引用。两种纹理默认点采样。
- 双击 / Enter 激活 assets 中的非参考 PNG 仍进入精灵编辑器；其他图片打开大图。预览不改导入设置，Inspector 里的 RGBA8 占用是缩放后的预览缓冲，不是磁盘大小或游戏显存。PNG 的 PPU、轴心和边距取旁车文件或默认设置。已有精灵草稿须先应用或还原。

## 集成和验证

列表右侧显示文件大小，按二进制 1024 换算 B、KB、MB、GB。显示逻辑文件长度，不是磁盘分配大小。Windows 未展开的文件夹完成扫描后可显示递归合计。展开时优先显示直接子项数。… 表示加载中，~ 表示不完整统计，— 表示无法统计。未跟随目录联接、重解析路径和硬链接；超出 16 层、240 字符、每项 512 个目录/32768 个枚举结果或遇到权限、非法名称等问题时保留可读部分。每次调用最多检查 32 项，目标 2 毫秒后让出；单次磁盘系统调用仍可能更慢。

使用者在页面可见期间每次循环调用 `if (browser.tick(b)) { v.dirty=true; }`。结果缓存到下一轮完成；每轮结束 2 秒后重新检查目录时间和文件修改时间/长度，递归变化不依赖顶层时间传播。切页和关闭时 `browser.close(b)` 释放正在枚举的句柄；重新进入请调用 open。

`browser.view()` 创建状态；`browser.open(b, projectRoot)` 读目录；`browser.draw(b,v,zh,right,y)` 在 0..right−4、y..height−28 绘制；`browser.event(b,v)` 消费控件内事件。宿主只在 Project 页可见且无浮层输入时调用，优先于全局快捷键。open 后默认获得键盘焦点，点其他控件自动失焦；宿主通过快捷键切换到其他窗格或进入模态编辑时调用 browser.blur(b)。点击浏览区再次激活。浏览器只消费自己负责的快捷键；聚焦时截住普通文字和场景工具按键，Ctrl+P、Ctrl+Shift+C 等交还宿主。单击行或键盘移动选中项时 b.picked 为 true，用于宿主清除旧预览；下一次事件重置为 false。PNG 双击或 Enter 激活成功后 `b.selected` 为 assets/ 下正斜杠相对路径，宿主使用后重置空字符串。宿主消费 `b.inspect` 和 `b.enlarge` 处理只读预览。绘制只登记可见缓存缺项，每次 `tick` 在帧间同步解码至多一张缩略图，缓存最多 256 项（最长边 128，按路径、长度和修改时间失效）；大图独立保留一张，最长边 1536，换通道重新解码。大文件或慢盘可能阻塞当次操作。切目录或关闭 Project 时释放缩略图，退出前在 GL 上下文存活时释放 Inspector 纹理。

```powershell
../wang/target/release/wang.exe test tests/AssetIcons.test.wang -j 1 -v
../wang/target/release/wang.exe test tests/AssetIcons.test.wang -j 1 -v --native
../wang/target/release/wang.exe test tests/Browser.test.wang -j 1 -v
../wang/target/release/wang.exe test tests/Browser.test.wang -j 1 -v --native
pwsh -NoProfile -File tests/browser.ps1 -AllowForeground
pwsh -NoProfile -File tests/texdecode.ps1
pwsh -NoProfile -File tests/texture-workspace.ps1
# 额外在一次性工程中经 Build Settings 实际构建 Windows 玩家
pwsh -NoProfile -File tests/texture-workspace.ps1 -Build
```

本机验证：Windows x64，NVIDIA GeForce RTX 5070 Ti。39 项浏览器测试与 4 项图标测试在解释器和原生后端均通过。原生窗口测试仅在脚本生成的临时工程中写入夹具，不运行用户工程代码。窗口通过 WM_LBUTTONDOWN、WM_KEYDOWN 和 WM_CHAR 定向送入事件；滚轮、部分搜索词、超时和越界情况由测试驱动模拟。测试需要 NTFS 的稀疏文件、目录联接和硬链接支持。

- 复验单击选择、双击（包括超时和位置越界）、Enter、Backspace、路径跳转、键盘滚动、Ctrl+F、Esc、失焦与重新激活、图片单击仅选中、Space 只读预览与文本单击不展开、旧预览清空、双击与 Enter 交接、文本预览及拒绝非法内容。
- 1100 文件目录、4100 项截断、UTF-8 跨块、硬链接及目录联接拒绝、3 GB 稀疏文件的无符号长度、子目录内容由 1536 B 更新为 7 B、增量统计上限。小窗口探针每帧命中项少于 30。
- GPU 探针检查列表、网格、大小列、实际色块与缓存更新，解码探针读取通道像素。工作区探针另外检查选图、缩放、坏图、切换时保护精灵草稿及设置入口。

## GLB GUID 引用

选中带 .meta 旁车的 GLB 时，GUID 底栏提供 **应用**（Apply）。它把当前选中的单个场景对象的网格替换为 guid:<uuid>，子网格索引归 0，保留其余字段；原为空物体的节点补上白色材质以维持行合法。变更走撤销/重做，引用由场景读取与播放器按 GUID 解析。无 GUID、多选、冲突文档或在宽面板下拒绝执行并在状态栏说明。
