# BlackEngine Editor

工作区采用紧凑深色布局。层级、项目文件和控制台每行 20 像素。按 **Ctrl+,** 打开项目设置，搜索字段或替换项目图标。按 **Ctrl+6** 打开独立的 code 窗口。

**[项目 Wang 扩展与热重载](docs/desktop-review.md#项目-wang-扩展与热重载)**　点击顶部「Wang 扩展」创建示例。检查代码后选择「信任并启用热重载」。保存 `Editor/Extensions.wang` 或其导入模块，即可更新预览器、播放栏、检查器和项目设置。示例包括[入口](examples/hot-extensions/Extensions.wang)和[项目端 API](examples/hot-extensions/EditorApi.wang)。

**[方法回调示例](examples/hot-extensions/Extensions.wang)**　把类和方法写在项目 `Editor/Extensions.wang`。Wang 自动构造入口。按钮直接标在方法上，条件方法返回 bool，字段变化后可运行校验或计算。游戏共享源码用 `@Editor.*` 和 `@Editor.Only`，玩家构建剔除这些声明和元数据。

**[注解绘制](docs/desktop-review.md#用注解生成控件)**　用 `@Editor.Inspector` 声明每个对象的属性，用 `@Editor.ProjectSettings` 声明共享设置。字段增删、改名和类型变化均支持热重载。[注解 SDK](examples/hot-extensions/EditorApi.wang) 使用 Wang 的 `nameof`、`typeof` 与字段反射。

[本机草稿恢复](docs/document-history.md) · [文件浏览与选择](docs/browser-scale.md) · [层级导航](docs/hierarchy-bench.md) · [整窗基准](docs/editor-bench.md) · [生产验证差距](../docs/editor-production.md)

[Apple Silicon Full 包](../docs/desktop-distribution.md)可直接打开 `bootstrap/macos-arm64/bin/Editor`。要让 Agent 检查工程并预览局部修改，见[局部编辑与冲突处理](docs/agent-local-edit.md)。

首次从源码构建或 GUI 缓存缺失时，在引擎根目录运行 `pwsh -NoProfile -File tools/prepare-gui.ps1`。日常运行 `pwsh -NoProfile -File ./tools/be.ps1 editor build` 编译原生程序。打开工程、主题和布局见[工作区指南](../docs/unified-editor.md)。

从源码仓库根目录运行 `pwsh -NoProfile -File ./editor/tests/preview_guard.ps1 -Engine $full`，检查解压后的 Full 包能否拒绝过期预览。`$full` 指向解压根目录。Windows x64 上可运行 `pwsh -NoProfile -File ./editor/tools/verify-ui-headless.ps1` 做 [HD 无窗口回放](docs/headless.md)。仅在改动涉及绘制且回放通过后追加 `-Render`。

3D 网格的 **Material → Remove** 可移除材质组件；**+ Add Material** 重新添加，详见[操作说明](docs/desktop-review.md#3d-材质)。

本目录包含原生编辑器源码。下文覆盖 Windows x64 工作流。编辑器、窗口及 GPU 调用使用 Wang。本地引擎包位于 `../packages`，GUI 使用锁定的 Git 依赖。

**[0.1.0 工作区操作指南](docs/desktop-review.md)** · [Inspector 组件操作](docs/desktop-review.md#inspector-组件操作) · [键盘改键](docs/keyboard.md) · [手柄改键](docs/gamepad.md) · [文件与目录大小](docs/browser.md) · [字体与语言](docs/localization.md) · [业务工具栏示例](examples/Editor/Extensions.wang) · [诊断日志](docs/journal.md)

**[3D 材质](docs/desktop-review.md#3d-材质)**：选择对象，在 Inspector 中分配贴图层、检查平铺接缝、切换共享配色或自转。也可在 Project 选中已映射的贴图，按 Ctrl+Enter 应用。Scene 和停止播放的 Game 同步显示材质；在 Scene 的 Gizmos 菜单可以切回基础色对比。

**[Spine 动画预览](docs/desktop-review.md#spine-动画预览)**：在 Project 选中 `.spine.json`，按 Ctrl+Enter。在同一个时间点对比 UI 画布与 3D 透视效果。

**[目标平台](../docs/build-targets.md)**　文件 → 平台构建设置。鸿蒙独立列出。用 + 创建本地平台或从固定 Git 提交安装，用 − 移除项目平台，输入原 ID 可恢复源码。

**code 文档与网页**　README.md、docs/ 下的 Markdown 以及 web/ 下的 HTML、CSS、JavaScript 和 TypeScript 支持语法高亮、补全和结构导航。Ctrl+Shift+N 找文件，Ctrl+B 跳到声明，Ctrl+/ 切换注释。TypeScript 支持 .ts、.d.ts、.tsx、.mts、.cts 的文本编辑，不安装运行环境，也不会执行脚本。

**[移动端导出](docs/desktop-review.md#移动端导出)**：在 Build Settings 构建 Android 开发版 APK、AAB，或导出 iOS 的 Metal 工程源码。

**[WebGPU 导出](docs/desktop-review.md#浏览器与小游戏导出)**：Build Settings 里分别选择 Web、微信或抖音。浏览器目标支持 2D / 3D，两个小游戏目标支持 2D。

**[Scene 精确摆放](docs/desktop-review.md#网格与吸附)**：W / E / R 拖动时按 Ctrl 做增量调整。点 Snap 打开自动网格对齐，旁边的步长下拉可搜索设置或把选中物体按轴移到最近网格点。

**[空物体和分组](docs/desktop-review.md#层级与对象)**：在 3D Scene 中选中同级物体，Ctrl+Shift+G 建空父级，输入组名后回车。Shift+H 单独查看整组，再按恢复。空物体本身不会被打包成可见网格。

**[启用与停用](docs/desktop-review.md#启用与停用)**：Inspector 名称左侧复选框或 Shift+Alt+A 切换对象启用状态，保存后影响构建和热更。只想临时隐藏时用 H。

## 构建与打开

**[联机双开调试](docs/desktop-review.md#本机联机双开)**：手动启动 Tools → Start sync server，选择帧同步或状态同步后用 F6 双开。Ctrl+Shift+P 同时暂停两席，Ctrl+Alt+P 单步。两席标题显示确认的 tick；姿态或粒子摘要不一致时暂停检查。需要配套的引擎与联机服务。

使用 pwsh 7.7+ 和当前 Wang Release 编译器。[wang.toml](wang.toml) 声明 `wang-gui` 标签，[wang.lock](wang.lock) 固定提交。原生构建、窗口测试与打包通过 `Get-BeGuiRoot` 核验本地缓存，从中读取源码和 `fonts/private` 字体。更新时按[升级流程](../docs/unified-editor.md#升级编辑器-gui-依赖)操作。工程与引擎用绝对路径。引擎依次取 `--engine`、`BLACKENGINE_ROOT`、包含 tools/templates.ps1 的上级目录，不用工程元数据指定的 SDK。打开工程不执行其代码；只有显式触发时才用受信安装中的固定脚本，通过 Win32 CreateProcessW 直接传给 pwsh -NoProfile -File，不执行拼接的 shell 表达式。构建、测试和运行可能执行工程代码，请仅对可信工程操作。未安装编译器、原生工具链或玩家时查控制台，不会回退浏览器。

## PM 工作台与设计参考图

在 BE 主窗口点右上角的 **PM** 或 **窗口 → PM 工作台**。项目根目录的 `PM/` 与 `assets/` 同级。首次打开只读，首次确认保存后创建 `PM/production.tsv`。旧工程仍可读取 `Editor/production.tsv`，保存到新位置后保留原文件。多人协作时以新文件为准。发现外部修改会拒绝覆盖。

1. 点击「新任务」，输入功能、负责人和起止日期，点选岗位与状态。前置任务填 ID，多个用英文逗号分隔。排期条按当前页日期范围绘制，筛选「阻塞 / 冲突」可检查前置任务和同一负责人的时间冲突。
2. 初稿、效果图、终稿可以放在 `PM/art/drafts/`、`PM/art/effects/`、`PM/art/finals/`，也可以在正式素材旁放 `assets/ui/_layout.png` 或 `assets/ui/_refs/home.png`。在 Project 选中图片，进入 PM 编辑任务，点对应栏的「用选中图」，再确认保存。也可以直接填项目相对路径。
3. 点击「初稿」「效果」「终稿」切换预览。点击「固定到工作区」把图留在场景或画布旁边，使用浮窗按钮切换左右位置、放大或关闭。它不会生成场景节点或修改 UI。

Project 中的 `REF` 表示仅供编辑器使用。按 Space 或双击可预览。参考图不计入包体大小，导入工具不自动生成运行时 GUID。要在游戏中正式使用，请复制到普通资源路径，完成导入后再绑定给游戏。详见[数据格式](docs/project-board-format.md)和[打包边界](../docs/production-metadata.md)。

## BuildConfig 构建流水线
在 **Build Config → 源码与变体** 新建或复制品牌包。同一平台可以有多个 AppID，分别选择正式环境、测试环境、版号审核或政府审核。远程 Worker 按提交时的快照增量同步代码与资源，可以指定本地分支、HTTPS origin 分支和 commit，也可叠加本机未提交修改。参见[使用说明](docs/desktop-review.md#源码与变体)和[配置示例](examples/build-variants.json)。

本机构建无需安装或启动 Worker。需要远程构建时，在 **管理 Worker** 中复制部署指引，交给目标机的 Agent 按需准备。编辑器只登记服务地址，不要求 SSH。

按 **Ctrl+Shift+B** 直接选择首包平台、启动场景和 Development Build，或切换到热更进行版本管理与增量打包。参见 [Build Config](docs/desktop-review.md#build-config) 和 [Worker 注册及诊断](docs/desktop-review.md#注册和管理构建-worker)。点击 **高级流水线** 后可新建或复制配置，编辑允许构建的类型和有序节点。保存后在目标页点击「预览」，核对节点与目标，再点击「构建首包」或「执行热更」。切换页签保留草稿并清除旧预览。只对可信项目执行构建。打开项目和预览流程都不会调用用户脚本。

每份配置都是独立的 Editor 数据资产，保存为 `Editor/BuildConfigs/<id>.json`。可复制[离线包](examples/BuildConfigs/offline.json)、[小游戏](examples/BuildConfigs/mini.json)或[完整发布](examples/BuildConfigs/release.json)到该目录。配置 ID 与文件名一致。切换执行范围保留两条链路。「全部」允许两个页签分别运行。命令行未指定 `-BuildLane` 时沿用配置范围，「全部」按首包、热更的顺序执行。

| 链路 | 节点 | value 的含义 |
| --- | --- | --- |
| 首包 | `player` | 已有 `build.profiles.json` 的 Profile ID。调用原有平台打包工具，保留平台和签名要求 |
| 首包 | `wechat`、`douyin` | 小游戏 Profile 名，可留空。使用已有客户端远程设置，不自动部署 |
| 热更 | `wechat`、`douyin` | 仅打包远端图集、音频或高清资源，输出 BEAB 和清单，跳过游戏代码、首包及 IDE 文件 |
| 热更 | `archive` | `build/cooked` 等专用资源目录。用 `BLACKENGINE_AB_KEY` 指向项目外的 32 字节密钥文件，生成单个加密 BAB1 包 |
| 热更 | `feed` | 正整数版本号字符串。用 `BLACKENGINE_FEED_PEM` 指向项目外的 P-256 签名私钥，生成 BE4 目录和分块 |
| 热更 | `existing` | 指定 `build/` 或 `dist/` 下的 AB 文件、BE4 目录或小游戏 remote 目录 |
| 热更 | `local` | 留空。将前一份产物同步到项目 `.local-cdn-server/`，不启动服务器 |
| 热更 | `cdn` | 引用站点 ID，将前一份产物上传到该站点。可重复添加不同站点 |
| 任一 | `extension` | 本机已安装的节点 ID。调用 `BLACKENGINE_BUILD_NODES/<id>.ps1 -Request <json文件>` |

没有投递节点时产物留在本地，完全不需要 CDN 配置或 rclone。首包要加载热更时，须在原有客户端配置中设置对应的资源地址、包格式和信任公钥。小游戏使用同一 Profile，开启 `remote.bundle` 和 `remote.manifest`，并保持资源分组一致。切换上传站点不会改写已安装客户端的地址。

自定义节点接收 `be.build-node/1`，字段包括 `project`、`name`、`lane`、从 0 开始的 `index` 和当前相对路径 `artifact`。可用它做前置检查、处理产物，或先生成自有 AB 再接 `existing`。节点退出码非零即失败。扩展目录使用项目外的可信绝对路径。

自动化可从引擎根目录显式运行同一份配置。下例只打离线包。

```powershell
$tool = './editor/tools/build-config.ps1'
$plan = & $tool -Project $project -Action Plan -Name offline | ConvertFrom-Json
& $tool -Project $project -Action Build -Name offline -Expected $plan.token
```

## 热更 AB 上传

从 **窗口 → CDN 管理** 或工具栏 **CDN** 进入。左边切换本机模拟或多个远程站点。新建、复制、编辑和删除站点会更新 `Editor/cdn.json`。保存后在构建窗口重载即可切换引用。手动上传使用站点的 `source`，流水线上传使用当前产物。预览不会联网。确认上传会覆盖同名对象，不删除其他文件。上传前先核对实际远端、桶和前缀，`baseUrl` 用于访问和缓存操作。

- **本机模拟** 默认只监听 `127.0.0.1:6570`。选择 Auto 同时服务 AB 和 BE4。Static 会开放目录内的其他普通文件，请保持目录只存放可公开资源。
- **云存储** 参照[五家云站点模板](examples/cdn/cdn.json)。将 `BLACKENGINE_RCLONE` 设为本机 rclone 可执行文件的绝对路径。用 `rclone config` 在项目外配置同名远端和授权。阿里云 OSS、腾讯 COS、AWS 及兼容服务使用 [S3 后端](https://rclone.org/s3/)，谷歌使用 [GCS 后端](https://rclone.org/googlecloudstorage/)，火山引擎使用 [TOS 的 S3 兼容配置](https://docs.volcengine.com/docs/torch-object-storage/accessing-tos-with-rclone?lang=en)。密钥、账号密码和云端 CLI 配置不要放进项目。
- **SSH** 选 `ssh` 模板，`remote` 填机器别名，例如 `qa-east`。将[机器模板](examples/cdn/machine.json)复制到项目外的 `BLACKENGINE_CDN_MACHINES/qa-east.json`，填写主机、账号、端口、根目录及已核验的 known_hosts 文件。密码从本机环境变量 `BLACKENGINE_CDN_PASSWORD_QA_EAST` 读取，密钥用 `keyFile` 指定。默认 `password,key`，可选 `key,password`、`password` 或 `key`。仅在同一机器和账号上切换认证方式。主机校验或写入出错会停止。目标目录为 `root/bucket/prefix`。[rclone SFTP](https://rclone.org/sftp/)
- **上传后处理** 默认关闭。站点的 `cache` 可选 `refresh`、`preheat` 或 `both`。阿里云可用 `cacheAdapter: "aliyun"` 配合已登录的 `BLACKENGINE_ALIYUN` CLI 绝对路径。先提交[刷新](https://www.alibabacloud.com/help/en/cdn/developer-reference/api-cdn-2018-05-10-refreshobjectcaches)，再提交[预热](https://www.alibabacloud.com/help/en/cdn/developer-reference/api-cdn-2018-05-10-pushobjectcache)。成功表示请求已提交，节点不会等待边缘缓存全部生效。其他厂商使用自定义缓存适配器。

**单独修复某一家厂商** 时，把 [cdn-rclone.ps1](tools/cdn-rclone.ps1) 复制到本机可信目录 `BLACKENGINE_CDN_ADAPTERS/ossfix.ps1`，修改后只在相应站点填 `adapter: "ossfix"`。自建厂商也可直接实现这个接口，无需重编译。适配器每次接收 `-Request` 指定的 `be.cdn-upload/1` JSON。按 `assets → catalog → release` 顺序处理非空批次，`directory` 是该批次的临时快照，`files` 含相对路径、字节数和 SHA-256。缓存适配器接收 `refresh` 或 `preheat` 及 `urls`。任一步失败都会中止，已上传对象不会回滚。扩展需等待操作完成再退出，每步限时 15 分钟。

## 工作流

- **[粒子检查器](docs/particles.md)**：在 GPU gameplay 工程中打开 Tools → Particle Inspector，切换 Canvas、逐帧检查 Wang 发射器、编辑参数并保存到 `assets/particles.json`。已启用粒子的 Live 玩家无需重启，首次启用被裁掉的模块需重启 Live。构建 Editor 还需同级 BlackEngine 下的 `packages/player-emitter` 与 `src/particles`，安装包附带对应源码。

- **[工作区布局](docs/desktop-review.md#工作区布局)**：没有已保存布局时默认 **2 by 3**。左上是 Scene，左下是 Game；右侧依次为 Hierarchy、Project / Console / Agent 和 Inspector。窗口变窄时 Hierarchy 移到 Project 上方。旧布局继续生效；用右上 **当前布局名 → 2 by 3** 切换，**Default / Tabbed** 可回到原来的标签式布局。
- **[Scene 镜头](docs/desktop-review.md#scene-镜头与导航)**：3D Scene 打开时使用 Persp（透视），默认 Natural 根据视口宽高限制视角，减少宽屏边缘拉伸。点 Persp 或按小键盘 5 可切到正交。Long 进一步减弱透视，Classic 保留旧效果。仅影响编辑视图。
- **[Game 工具栏](docs/desktop-review.md#game-工具栏)**：为 P1、P2 分别设置画幅、方向与缩放。嵌入播放时可按席静音、禁用游戏键盘、查看原生玩家的呈现帧率和累计帧数。这些设置不改变工程分辨率或游戏逻辑速度。
- **嵌入播放**：在带 gameplay 的可信工程里保存后点 ▶（Ctrl+P）。Game 显示构建、校验和启动进度，可查看 Console 或停止。2 by 3 下可同时看 Scene 和原生玩家；经典布局切到 Scene 时隐藏玩家。[启动与排错](docs/desktop-review.md#嵌入播放)
- **对象与资源辨识**：Hierarchy 用图标、名称、类型与角色槽位识别对象，宽栏同时列出 ID 和 GLB 网格编号。Project 对场景、预制体、JSON、FBX 等显示[分类图标](docs/browser.md#资源图标)。
- **[Scene 显隐与拾取](docs/desktop-review.md#层级与对象)**：H 隐藏或显示所选对象，Shift+H 隔离与还原。Hierarchy 的手形按钮让鼠标穿透可见物体，不影响 Game 或打包。
- **[Hierarchy 编辑](docs/desktop-review.md#层级与对象)**：F2 在单选行直接改名；+ 或右键层级空白处搜索创建 Cube、Plane、Pyramid。多选右键保留原组与当前对象。Ctrl+S 写入磁盘。
- **[多选与批量编辑](docs/desktop-review.md#多选与批量编辑)**：Ctrl 点选、Shift 连选、Ctrl+A 全选筛选结果；Inspector 逐轴编辑，W/E/R 相对变换，Ctrl+D 复制，Delete 删除。一次操作一次撤销。运行 `pwsh -NoProfile -File tests/multiselect.ps1` 在临时工程中验证。
- **[父子变换与同级排序](docs/desktop-review.md#层级与对象)**：3D 场景中，单选拖到另一行中央挂接，拖回场景标题脱离，保留世界变换。蓝线插入、Ctrl+↑/↓、右键首尾排序均按完整同级子树移动。用 `pwsh -NoProfile -File tests/parent_ui.ps1 -Players` 验证窗口交互与四端场景烘焙结果。
- **[整棵子树编辑](docs/desktop-review.md#层级与对象)**：Ctrl+D 原位创建副本，Delete 删除分支，Ctrl+C 或 Ctrl+X 后在目标上按 Ctrl+Shift+V 保留局部变换粘贴为子项；想保持画面中的位置，在右键菜单选 Paste as Child (World)。一次操作可用 Ctrl+Z 整体撤销。
- **[移动手柄](docs/desktop-review.md#移动手柄)**：按 W 后拖箭头沿单轴移动，拖彩色方块沿平面移动。X 切换 Global / Local，Shift 拖中心沿视图平面移动。
- **[框选与穿透拾取](docs/desktop-review.md#框选与穿透拾取)**：W/E/R 下从空白处左拖框选可见对象，Q 左拖平移。Ctrl+右键搜索重叠对象，或在同一位置反复单击轮选。

- **Inspector 搜索**：在 Scene 选中 GameObject，按 Ctrl+Shift+F 或点对象名下方的搜索框。输入 `Transform` 查看整组，输入 `缩放` 只看缩放字段。Enter 跳到首个匹配字段。[搜索操作](docs/desktop-review.md#inspector-搜索)

- **资源缩略图**：Project 搜索框旁切换列表、网格和大图。选中 PNG、JPEG、BMP、GIF、ICO、静态 SVG 或 `.betex` 后按 Space 在 Inspector 看像素、尺寸与通道。双击 assets 下的 PNG 进入精灵编辑器。[图片格式限制](docs/browser.md#图片与纹理)
- **[内置 code 窗口](docs/desktop-review.md#code-脚本与文档)**。按 Ctrl+6，或在 Project 中双击 Wang 脚本。窗口提供多标签编辑、结构导航、补全和可搜索的 Wang 与 BlackEngine 离线文档。首次保存需确认脚本写入权限。Windows 上可用 Shift+Enter [交给外部编辑器](docs/desktop-review.md#project-与外部编辑器)。
- **[录制教学视频](docs/desktop-review.md#录制教学视频)**。点击右上角“录制视频”，可选整个编辑器窗口、Scene 或 Game。整窗录制会标出鼠标和点击位置。按 F12 或点红色停止按钮保存无声 MP4。
- **[项目设置与搜索](docs/desktop-review.md#项目设置与构建设置)**。按 **Ctrl+,** 后直接输入关键词，或在设置里按 **Ctrl+F**，用方向键和 Enter 跳到目标字段。**Ctrl+Shift+B** 打开首包和热更配置。**Ctrl+K** 可[全局搜索](docs/desktop-review.md#全局搜索与构建配置)对象、项目文件、菜单和设置。
- **[项目图标与扩展模块](docs/desktop-review.md#项目图标与扩展模块)**。在项目图标页选择 `assets/` 里的图片。扩展模块页可以创建示例，在 code 里修改声明并重新载入。[多模块示例](examples/Settings/settings.beui)

- **场景 Ctrl+1**：在 Hierarchy 点选或按 Ctrl+K 搜索，也可点几何物体选择。按住右键拖动观察，WASD 移动、QE 升降，滚轮按鼠标位置缩放。检查器可改 `position`、`scale`、XYZ 旋转（面板输入度，磁盘保存弧度）、`rgb`。分轴编辑，Tab / Shift+Tab 切换字段，颜色用六位 HEX。这里是 `assets/main.scene` 的几何编辑视图，不模拟完整光照、行为和纹理。原生预览委托引擎的 `live-graph.ps1` 构建并运行独立玩家。
- **游戏 Ctrl+2**：编辑 `game.settings.json` 标题、倍率 1–4、配色 0/1、宽高 240–8192。可一键 1920×1080、选择设备和交换横竖方向。设备列表来自工程的 `assets/devices.json`；输入过滤，↑↓、PgUp/PgDn、滚轮导航，Enter 或点击确定。仅是实际像素尺寸选择，不模拟机型性能、系统或屏幕，旧游戏的像素画逻辑分辨率不会因此提高。
- **输入和保存**：点击字段默认为全选替换，左右键可切换为在末尾追加，支持 Ctrl+V、退格、Esc 取消，Enter 应用。Ctrl+S 保存当前文档，Ctrl+Z/Y 对当前文档撤销或重做，最多 48 个回退步骤。应用修改只改内存。脏文档会保护系统关闭按钮，请先保存或重载。重载脏文档需再次确认。
- **运行**：F5 构建并启动外部原生游戏，Ctrl+B 构建；检查、测试、验证、回放分别对应 Check、Test、Verify、Replay。停止按钮结束此工具启动的进程树。模板图和回放帧是静态只读 PNG，并不是实时游戏。游戏与附加场景的发布方式不同。
- **Project / Console / Agent**：Project 单击选择，双击或 Enter 才进入目录或打开文本。Console 可搜索、分级过滤、折叠、查看详情。Agent 面板可复制基于当前选择的定位命令或文档草稿。磁盘轮询约 0.9 秒：有效且没有本地编辑时自动载入，有冲突则提示且拒绝覆盖。先复制草稿，再重载合并。保存时重算 SHA-256，使用同进程组可见的命名互斥量串行化编辑器写入，最后由 Wang 的原子写接口替换单个文件；未使用互斥量的外部进程在文件比较与替换之间仍有竞争窗口。无跨文件事务。

## 应用身份（只读）

进入 **Game** 点击检查器的版本栏；Project 标题栏足够宽时也可点 **player.settings.json** 按钮。这里查看完整 Application ID、版本、构建号；长 ID 分行显示，复制按钮复制原始 ID。此视图只读，不会执行工程代码。双击 Project 文件列表中的同名文件则会使用外部编辑器。源文件按约 0.9 秒轮询，GPU 项目启动前再次读取；工程应使用受信引擎，由构建器完成最终校验。

```powershell
$player = & $editor --project $project --inspect player | ConvertFrom-Json
$player.value
# 仅旧工程尚无文件时，由使用者显式初始化，不要为升级中的游戏更换 ID：
pwsh -NoProfile -File ../BlackEngine/tools/player-identity.ps1 -Project $project -Initialize
```

文件位于项目根目录，最大 4096 字节，键仅限 `format: "be.player/1"`、`applicationId`、`version`、`build`。已有文件出错应先修复：检查重复或未知键、链接、ID（至少三段小写字母开头，每段至多 32 个字母数字，总长不超过 96，避开引擎与系统保留名称）、规范版本 1.0.0–255.255.65535 以及整数构建号 1–9999。标题来自 `game.settings.json`，不是身份。缺失、格式错误或不安全时仍可打开工程并继续编辑原有两份文档，但会提示修复，阻止 GPU 项目的 Play、Build、Verify、Live。`--inspect player` 成功返回只读标志、整份文件的 SHA-256 和校验后的值；失败或尝试 `--patch player` 返回退出码 2。不会自动补写、迁移或生成 ID。

验证：`pwsh -NoProfile -File verify-identity.ps1` 使用临时项目，需本机支持创建 NTFS 符号链接和硬链接。2026-12-12 Windows x64 / RTX 5070 Ti：解释器与 native 各 8/8。证据 `build/identity-final.log`、`build/identity-a9ae931dfc054d94b0814cecf456e268/{valid.png,invalid.png,missing.png}`。验证 4096/4097 字节、重复字段、错误类型、嵌入 NUL、硬链接及符号链接拒绝；打开有效和无效项目均未运行代码，缺文件时 F5 也未创建文件或启动子进程。另见 `build/identity-demo2d.log`、`build/identity-demo3d.log` 的编辑器回归。

## Agent 命令

以下接上文变量，可绕过图形界面直接调用原生二进制。先读后写，`revision` 是整个文件的 SHA-256，不是节点摘要。编辑器用节点 ID 定位，仅替换目标值的 JSON 文本；不把整份场景交给可能改写浮点值的序列化器。

```powershell
$row = & $editor --project $project --inspect scene --node 1 | ConvertFrom-Json
& $editor --project $project --patch scene --node 1 --expect $row.revision --rgb 12ABEF --position '-0.8,0.8,0.45'
$game = & $editor --project $project --inspect game | ConvertFrom-Json
& $editor --project $project --patch game --expect $game.revision --device xiaomi-pad-6 --orientation portrait --speed 2
```

省略 `--node` 可读取全部场景，但写入必须定位节点。游戏还可指定 `--title`、`--palette`、`--width`、`--height`。朝向值为 landscape 或 portrait。成功返回 JSON；无效输入退出 2，过期版本或冲突写入退出 3。不要在冲突时自动覆盖。仅面向模板 JSON，场景上限 65536 字符、设置 4096 字符；普通十进制，不支持科学计数法、转义字段名。检查器只验证其可编辑的字段及基本结构，最终烘焙器仍是完整协议的权威。不是任意项目的安全沙箱。

## 测试与证据

```powershell
pwsh -NoProfile -File ./verify.ps1 -Live
```

默认验证两套工程的 CLI、解释器和独立原生测试、窗口消息和 GPU 回读。可加 `-Id demo2d` 或 `-Id demo3d`。加 `-Tools` 测试、构建并实际运行原生游戏，`-Live` 还验证原生图预览。每次使用 `build/verify-<随机 ID>` 新建副本，测试不会编辑现有用户工程。测试驱动是真实 Wang 窗口，通过 PostMessageW 向测试窗口发送鼠标、键盘和系统关闭消息，读取实际 GPU backbuffer；PowerShell 只做编译、断言与 BMP 转 PNG。

2026-12-12，Windows x64、NVIDIA GeForce RTX 5070 Ti，文档测试解释器与 native 各 3/3。两模板验收记录保存在本机 `build/final-verify.log` 及对应会话的 `demo2d/`、`demo3d/`：`events.log`、`scene.png`、`game.png`、`devices.png`、`conflict.png`、`agent.png`、`replay.png`、`live.png`。窗口检测与退出码不是对全部玩法的覆盖。

限制：固定面板布局，客户区最小 1110×683 物理像素，字段尚无富文本、完整 IME 光标选择、多窗口支持。模板视图使用简化的几何排序与选择区。100 次选择器开关压力探针中，场景解析改为按变更缓存后，原生编辑器进程峰值工作集采样约 918.5 → 93.8 MiB；后一次仍观察到约 74→94 MiB 增长。可在测试会话用 `bin/BlackEngine-Editor.exe <带测试标志的工程> <引擎目录> <证据目录> stress` 复验；未证明长时间无内存增长。

## GLB 模型场景

新建模板时附加 `-ScenePreset models` 即可。场景仍为 `assets/main.scene`，不是 Demo 玩法本身。GLB 按层级或 Ctrl+K 选择；检查器显示相对路径与 `meshIndex`。网格引用为只读，Agent 和 UI 都可改变换与基础色，照常使用整份场景的 revision；不会回写 GLB、资源图、其他节点或夜间场景。颜色有运行时 tint 覆盖时，原生预览可能使用图中的调色板而非节点 RGB。

- 编辑器直接解码模型局部坐标，并以硬件 OpenGL 绘制带深度的三角面；不执行项目脚本，不调用外部转换器。正交与透视编辑视图使用主资源组纹理、共享色、环境光与平行光；没有 NORMAL 的 GLB 使用三角形面法线。3D 场景基础几何与 GLB 共享深度测试，选取使用同一投影。停止播放时 Game 默认预览场景主相机。Edit camera 可编辑镜头，Guides 在 Scene 显示取景框。此时不运行项目动画、后处理或行为。
- 单击 **原生预览 Live** 才启动独立 GPU 玩家。只替换 GLB 时，Live 由引擎跟踪变化；编辑视图按文档快照绘制，可手动重载模型，保存或启动 Live 时也会复核数据。坏模型拒绝，保留已有画面。Agent 的 revision 不含依赖文件，不能当作跨文件提交锁。
- 编辑器仅支持受限 GLB 2.0：单一内置 BIN、TRIANGLES、float32 VEC3 POSITION、可选同规格 NORMAL、可选 unsigned 8/16/32 索引，禁止外部 URI、带权重蒙皮、压缩和稀疏访问。每个模型 ≤32 MiB、总计 ≤64 MiB / 64 个文件；每个 mesh ≤256 个图元、总计 ≤65536 三角形。仅接受不超过 32 KiB 的 ASCII JSON 块、普通十进制数及幅值 ≤10000 的坐标和法线。模型仅可放在 assets 内，使用 ASCII 相对路径、正斜线及小写 .glb 后缀，拒绝重解析点和越界访问。支持中文工程目录。此子集较引擎烘焙器更严格，不是通用 glTF 实现。

```powershell
pwsh -NoProfile -File ./verify.ps1 -Models -Live
```

Demo2D 在新建副本中仅替换主场景、复制 models 目录，原有图和夜间场景保留；Demo3D 用 models 预设。测试涵盖 CLI 按字节修改、过期版本、非法路径/链接、meshIndex、坏块、越界访问器、NaN、非法索引，以及实际输入、撤销、旋转、GL GPU 回读和 Live 窗口。Windows x64 / RTX 5070 Ti：主场景 13586 个三角形；视口每隔两像素采样，编辑颜色与旋转相对初始画面分别有 1428 和 13413 个样点变化。证据位于测试输出的 `demo2d/`、`demo3d/`，含 scene.png、edit.png、orbit.png、live.png、events.log。live.png 为编辑器控制台与视图，判断外部玩家启动另查日志中的 committed=1 和原生窗口检测，不将该截图当作玩家帧。


## 2D Wang 游戏工程（demo2d + gameplay）

```powershell
$project = [IO.Path]::GetFullPath("$pwd/build/星海 2D")
pwsh -NoProfile -File ../BlackEngine/tools/templates.ps1 -Action Create -Id demo2d -ScenePreset gameplay -Project $project
& ./dist/BlackEngine-Editor.exe --project $project --engine (Resolve-Path ../BlackEngine).Path
```

**Scene** 查看模板的 `assets/sprites.png` 和 `assets/sprites-night.png`，点 main/night 刷新，点格子查看从 0 开始的 Tile 和左上角像素坐标。仅支持模板默认文件名、512×512 PNG 和 32×32 单元格。此处是只读图集检查器，不解析自定义资源图来猜测当前贴图；切换图片不会改变包选择。Hierarchy 与检查器编辑的是工具场景，不参与 2D 游戏绘制。

**Game** 中配色 0/1 对应 main/night。静态模板图和软件回放不代表实时 GPU 帧。保存设置后 F5 在原生窗口运行：WASD 移动、自动攻击、1/2/3 升级、R 重开。**Live** 监听资源，修改磁盘上的选中图集可触发签名更新；普通 Live 修改 Wang 源码需重新启动。场景或设置有未保存编辑时拒绝启动；只执行可信项目。

Windows x64 / RTX 5070 Ti，2026-12-12：`pwsh -NoProfile -File verify-gameplay.ps1 -Sprites -Live` 实测解释器与 native 各 5/5，程序打开不执行工程，点选夜版 24 号单元格、撤销配色、拒绝脏文档启动。Play 对应的构建探针 36 次回读；交互 Game.exe 窗口 PID 44436。Live 测试仅改一次性工程的日版图集引用，v1→v2 重用 7 块、取 1 块，窗口仍为 PID 63012；停止后还原图，场景、游戏设置和图的原始 SHA-256 全部一致。此检查验证窗口与提交，不把编辑器截图当玩家像素变化的证据。见 `build/sprites-live.log`、`build/gameplay-0ca7ae0579b946d196c98295f5c0707d/{atlas.png,night.png,settings.png,events.log}`。本轮另跑 2D 与 3D 不启动子玩家的编辑回归，日志 `build/sprites-demo2d.log`、`build/sprites-demo3d.log`。

## 3D Wang 游戏工程（demo3d + gameplay）

```powershell
$engine = (Resolve-Path ../BlackEngine).Path
$project = [IO.Path]::GetFullPath("$pwd/build/星海 GPU")
pwsh -NoProfile -File ../BlackEngine/tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -Project $project
$editor = (Resolve-Path dist/BlackEngine-Editor.exe).Path
& $editor --engine $engine --project $project
```

- **识别入口**：安全的 `src/gameplay.wang` 表示此工程自己提供游戏逻辑。带有明确 gameplay 声明但入口缺失或不匹配的工程拒绝打开。此模式的场景和游戏设置共同用于构建，不是两份独立演示。
- **静态视图**：打开项目不执行它的代码。各节点按 actor 聚合，槽位 1 居中，其他槽位沿圆环分开，标牌可选择该槽位的首个节点。这样即便多个移动物体初始局部坐标均为零，也能分别看到它们。该布局仅用于编辑视图，实际初始位置、得分、相机跟随、拾取显隐请运行项目查看。这里的方块、平面、金字塔和 GLB 共同使用真实 GPU 深度测试；使用主资源组的静态材质。Game 可在主相机和分槽视角之间切换，两者都不显示夜版运行效果。
- **绑定**：Inspector 的 Actor 为 0–16 的整数。0 或未指定为静态；1–16 对应项目游戏输出的变换槽。Ctrl+K 输入 `actor 2` 可快速筛选。变换编辑修改的是源文件的局部值，绝不保存显示偏移。Agent 同样按节点 ID 和整份文件 revision 编辑，例如：

```powershell
$row = & $editor --project $project --inspect scene --node 35 | ConvertFrom-Json
& $editor --project $project --patch scene --node 35 --actor 2 --expect $row.revision
```

- **运行与热更**：只在可信项目中手动触发。先保存场景和游戏设置。F5 通过引擎的模板 Play 构建并启动该工程的 Windows x64 原生玩家；游戏热更 Live 使用 `tools/live-graph.ps1 -Project <工程> -Launch`，单独构建原生玩家、监听资源修改并发布到本地签名会话，不复用其他项目玩家。普通 Live 代码变化需重新启动。停止按钮关闭本次启动的进程树。示范工程中 WASD 移动、Q/E 环绕、空格拾取、R 重置，配色 0/1 对应 main/night。回放仍然是旧软件演示，不是当前工程的 GPU 游戏画面。
- **验证**：`pwsh -NoProfile -File verify-gameplay.ps1 -Live` 在临时副本验证按字节修改、过期版本与非法 actor、层级和输入、重绑与撤销、脏文档阻止启动、Play 和 Live。检查实际窗口是否属于本编辑器启动的 Windows Job，消费监听器的 `committed=N elapsedMs=...` 日志，不把构建探针计为交互玩家。截图为编辑器 GPU 回读；玩家 GPU 探针另见临时工程 build/native-windows/evidence。

2026-12-12 Windows x64 / RTX 5070 Ti 复测：解释器和 native 各 5/5；证据 `build/gameplay-535e9ab94e2b44a5bdd523b3fab3c049` 的 scene.png、rebind.png、play.png、live.png 和 events.log。47 个节点、4 个非静态槽、21678 个三角形；Play 的 Game.exe 窗口 PID 12168。Live 使用单独的 LivePlayer.exe；在 Inspector 修改 visor 的颜色并保存后，监听器 v1→v2，重用 12 块、获取 2 块，前后窗口同属 PID 57404；停止后撤销、保存，原始 SHA-256 复原。该 UI 测试进程采样峰值工作集约 420 MiB（含多次 GPU 回读，不含游戏进程）。尚未验证长期编辑的内存上界。非游戏工程 Live 同样会话内构建，见 `build/gameplay-neutral.log`。

## Live 中调整倍率和配色

在 GPU 实战工程启动 **游戏热更 Live**。在 Game 检查器中，把倍率设为 1–4，配色设为 0（图默认组）或 1（night）。Enter 只应用到文档；Ctrl+S 保存后，支持 BPK3 的引擎才会发布。可一起编辑后保存，或用 --patch game --expect <revision> --speed 3 --palette 1 一次修改。撤销后再保存，会生成一个新版本。

上方绿色 **Live 已发布 vN / 3× / night** 来自本地验签提交，不表示已经呈现在 GPU 上；旁边的模板图和回放也不是实时画面。普通 Live 修改标题、尺寸与 Wang 代码仍需重新构建；兼容的玩法改动另见下方代码热更。Windows x64 已运行 verify-gameplay.ps1 -Sprites -Live 和 verify-gameplay.ps1 -Live。两个模板都通过了相同子进程内保存、变速零块下载、配色和撤销复原检查；截图在各次输出目录的 speed.png 和 palette.png。

## 代码热更（Windows x64，本地开发）

在可信的 2D / 3D GPU 实战工程保存场景和设置，按 Ctrl+P，首次选择「信任并播放」（Esc 取消）。本次打开期间的单人 Play 默认监听玩法代码和资源，停止后不再监听；仅打开工程不执行代码。独立预览保留在「工具」菜单：代码热更需逐次确认，资源热更不监听代码。

启动后在 code 窗口或外部编辑器修改并保存 src 下的 Wang 玩法函数。控制台 code-ready 仅表示编译完成，code-accepted 才是同一玩家接管成功。编译或试帧失败保留旧局，修改状态字段要重新启动。停止按钮关闭本次任务树。这不是沙箱，崩溃和死循环不能自动回滚。详见相邻 BlackEngine/docs/native-gameplay-reload.md。

```powershell
pwsh -NoProfile -File verify-gameplay.ps1 -CodeLive
pwsh -NoProfile -File verify-gameplay.ps1 -Sprites -CodeLive
```

2026-12-12，Windows RTX 5070 Ti：解释器、native 各 9 项通过。真实窗口验证取消授权、单独确认、临时源码变更、同进程接管、停止和文件摘要还原。使用修复长字符串 Replace 的 Wang CLI 原样替换源码，2D PID 87964、3D PID 52492，日志 build/fix-code2.log、fix-code3.log。旧 CLI 的原生 Replace 不适用于该长文本用例，须先更新运行时对象并重建 CLI。普通资源 Live 独立回归至 v6 / v5。

## 桌面交互回归

Windows 首次启动最大化，保留系统还原。Shift+Space 切换视图放大。新工程场景是 `assets/main.scene`，无 scene 声明且没有新文件的旧工程继续使用 `assets/game.scene.json`。默认不带任何项目工具，按项目自行注册[工具栏扩展](docs/toolbar.md)。见[操作指南](docs/desktop-review.md)。

在本仓用 `pwsh -NoProfile -File` 分别执行 verify.ps1、verify-authoring.ps1、verify-maximized.ps1、tests/grid.ps1、tests/scene.ps1、tests/perspective.ps1、tests/toolbar.ps1、tests/toolbar_groups.ps1。单测、Win32 消息和原生像素检查分开记录。Windows 之外未验证；透视 Scene、单层节点和项目工具 API 不等同完整 Unity 编辑器与插件系统。
