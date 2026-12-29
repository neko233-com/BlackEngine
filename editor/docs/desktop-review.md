# BlackEngine Editor 0.1.0 · Windows 工作区

## 实时预览管理

用 **窗口 → 实时预览管理** 或 **Ctrl+F9** 打开独立窗口。总开关暂停编辑器的自动预览时钟。Spine、FBX、粒子、战斗特效和 Canvas 可分别切换。总开关恢复时保留每项偏好，从当前帧继续。关闭管理窗口后，本次编辑器会话仍使用这些设置。

停止游戏也能打开这些预览。暂停自动播放后，可以继续拖动时间轴、步进或修改预览参数。预览时钟独立于游戏运行、物理模拟和联机 tick。

Spine 预览合并间隔低于 16 毫秒的轮询。以每毫秒轮询一次持续一秒为例，相同测试输入从 1,000 次姿势重绘请求降到 62 次，采样时间推进约一秒。

## Spine 动画预览

1. 在工程的 `assets/` 下放置 `hero.spine.json`、`hero.atlas` 和图集第一页指定的 PNG。三者应在同一目录，使用普通文件。没有同名图集时可以单独检查骨骼。
2. 停止 Play，在 Project 单击 JSON，再按 **Ctrl+Enter** 或点右下角 **Preview Spine**。单击只选中；双击或直接按 Enter 仍用 IDE 打开。预览不会运行工程脚本，也不会保存改动。
3. 在右侧切换动画。按 **空格** 暂停或播放，**← / →** 步进 1/60 秒，**Home / End** 跳到开头或结尾。可调整循环与 0.5×、1×、2× 播放速度。暂停后切换 **Canvas / World**，对比同一姿态的正交与透视投影。
4. 在左侧选骨骼，或打开骨骼显示后直接点关节。**Tab** 切换左右列表，**Ctrl+F** 搜索，方向键和 Enter 选择。**Esc** 先清除当前搜索，再退出预览。视图内左拖平移，滚轮缩放，世界视图右拖旋转，**F** 复位。修改源文件后点 **Reload**。

5. 含网格的骨架会在顶栏显示网格顶点数和三角形数。打开 **Wireframe / 线框** 查看拓扑；选择一根骨骼，顶点从蓝色（无影响）到金色（完全跟随）显示权重。关闭纹理可单看线框，隐藏骨骼仍保留当前选择。

支持 [Spine 4.3 region / mesh 子集](../../BlackEngine/docs/spine43.md)，按初始姿态的相对关键帧采样。JSON 限 128 KiB、128 根骨骼；图集文本限 64 KiB，单页 PNG 最大 2048 × 2048，不支持预乘透明度、旋转或裁边的图集。无效输入会清空旧画面。这里是资源预览，不会自动给 GameObject 添加组件，不支持二进制 .skel、linkedmesh、deform 时间轴或 IK。

在 Editor 根目录运行 `pwsh -NoProfile -File tests/rig_ui.ps1`，会创建临时 3D 工程并按 1920 × 1080 读回原生窗口。检查手套位移、纹理开关、关节选择、视图切换前后的像素、异常输入及工程文件摘要。另跑 `pwsh -NoProfile -File tests/rig_ui.ps1 -Mesh` 检查混合网格、双骨骼权重和错误恢复。另加 `-Drag` 才验证前台时间轴拖动，需保持测试窗口在前台。

## FBX 动画预览

停止游戏后，在 Project 选中 `assets/` 内的 FBX，按 **Ctrl+Enter** 或点击底栏 **预览 FBX**。可播放、暂停、用方向键步进和用时间轴定位。取样使用 FBX 中的骨骼权重，预览保持固定取景。

当前支持带内嵌单层骨骼动画的二进制 FBX 7400，单文件最大 16 MiB。预览显示无贴图网格。编辑器会提示不兼容格式、资源缺失和超出范围的文件。

## 全局搜索与构建配置

按 **Ctrl+K** 或点击顶栏的 **全局搜索**。选择范围，或输入前缀缩小结果。可以用空格组合多个关键词。上下键移动，Enter 打开，Esc 关闭。再次打开会保留上次范围与查询，直接输入即可替换。**Ctrl+Shift+K** 仍只搜索命令。

| 前缀 | 示例 | 选择结果后 |
| --- | --- | --- |
| `h:` | `h:actor 2` | 在 Hierarchy 定位场景对象，聚焦 3D 物体 |
| `p:` | `p:main.scene` | 在 Project 中选中文件，不执行文件 |
| `m:` | `m:BuildConfig` | 通过原菜单入口调用命令，保留信任确认 |
| `s:` | `s:分辨率` | 跳转到对应的项目设置 |

### Build Config

按 **Ctrl+Shift+B** 或从 **文件 → 构建配置** 打开。两个页签直接使用已保存的工程文件。首次打开默认选择本机平台、main 资源组和正式构建。构建前先保存场景和玩法源码。点击执行按钮后再次点击确认，只对可信工程执行。

**首包** 左侧选 Windows、macOS、Linux、Web、Android 或 iOS。在「启动场景」选择 `assets/game.graph.json` 中包含场景、贴图和颜色的完整资源组。每次只选一个启动组，同一场景可以有不同的配套资源。切换 **Development Build** 可保留调试绘制。Scene 回调始终排除。**保存配置** 写入 `Editor/build-config.json`，不会修改游戏身份、工程默认场景或版本。也可直接使用当前选项构建。

- **Build** 在构建机工程的 `build/` 下生成独立目录。原生桌面构建要求相应系统与架构。
- **Build And Run** 启动本机桌面 Player，或在回环地址启动 Web 站点并打开浏览器。Web 站点空闲 15 分钟后退出。Android 使用现有的设备安装与验证流程。iOS 输出 Xcode 工程。远程产物仅供下载，不会自动运行。
- **高级流水线** 可以编辑原有 BuildConfig 节点、打包小游戏和配置 CDN 投递。原有 `build.profiles.json` 继续兼容。平台 SDK、签名与扩展目标仍可从 **文件 → 平台构建设置** 管理。

**热更** 使用 BE4 资源包。构建机需将 `BLACKENGINE_FEED_PEM` 指向项目外的 P-256 私钥文件。首次构建完整包，此后可选择历史版本作为基线。灰度值范围 0–10000，10000 表示全量开放。构建只生成文件，不会上传或替换线上内容。

- `build/updates/<applicationId>/<版本>/feed/` 是完整可用的资源源目录。版本号必须递增，目录不会覆盖。
- `delta/` 只包含签名入口、完整目录和相对所选基线新增的 256 KiB 内容块。投递时保留基线的内容块，先同步内容块和目录，最后更新 `bundle.txt`。独立新站点应使用完整的 `feed/`。历史列表中的字节数只统计新资源块。
- 本机选择旧版并点击 **还原为新版本**，会核验签名和内容块，用新的版本号和灰度比例发布到本地目录。该操作不回退客户端版本下限。它恢复资源，不替换原生程序或玩法代码。接收 BE4 的 Player 仍须配置相应的更新源与公钥。

### 源码与变体

在 **Ctrl+Shift+B → 源码与变体** 选择本次首包和热更使用的输入。点击「保存配置」记住选择。原始工程的 `player.settings.json` 和 Git 工作区保持不变。

| 需要的代码版本 | 设置 |
| --- | --- |
| 当前工程，含未提交的改动 | 两个 Git 输入框留空，勾选本机修改。没有 Git 的项目也可用。 |
| 只构建已提交的 HEAD | 两个框留空，取消勾选本机修改。 |
| 指定本地分支 | 输入 `release/qa` 等本地分支名。 |
| 获取远程分支最新版本 | 输入 `origin/release/qa`。编辑器所在机器经 HTTPS 解析并拉取分支头，不切换分支。凭据由本机 Git 提供。 |
| 固定提交 | 输入 commit 哈希。若同时指定分支，提交必须位于该分支的历史中。 |

输入分支或 commit 会默认取消叠加本地修改。重新勾选即可加入暂存、未暂存、删除及未被 Git 忽略的新增文件。指定版本跟当前 HEAD 对同一路径有冲突时构建会指出路径。先把内存中的改动保存到磁盘。Git LFS 指针须先还原为实际资源文件。

**远程同步** 在点击确认构建后发生。编辑器筛选项目配置、代码、运行时依赖和资源，按 32 KiB 分块，向已认证的 Worker 查询缺失块。完整清单表示当前文件集，删除的文件不会从旧任务继承。Worker 复核摘要，在独立目录里重建输入。重新排队沿用最初的快照，重新点击构建才采集最新改动。同步范围与上限见 [build-snapshot.ps1](../tools/build-snapshot.ps1)。默认排除 Editor、测试、构建输出、隐藏文件及常见密钥文件。不要在源码或资源中放置凭据。缓存含项目源码和资源，只注册可信构建机。单文件最多 256 MiB，单快照最多 1 GiB、32768 个文件。

**多品牌与多 AppID** 先选目标平台，打开「源码与变体」，用「新建变体」或「复制变体」创建同一产品的多个发行版本。配置保存在 `Editor/build-variants.json`，可参考 [示例](../examples/build-variants.json)。构建只取当前选中的公开配置，不同步整个变体表。即便指定历史提交，也使用当前选择的变体，重试会固定该选择。

- `id` 是唯一配置名，`brand` 区分品牌。应用名称和 SVG 图标在构建副本内替换。可在配置文件中设置 `version` 和 `build`，省略时沿用选定版本的工程值。
- `applicationId` 是包标识。平台 `appId`、环境、市场、渠道和公开 HTTPS 接口供游戏或 SDK 读取，不会自动注册第三方应用。
- 常规发行用 `none`，中国版号审核用 `cn-license` 和市场 `CN`，海外政府审核用 `government` 并指定市场。审核变体使用正式构建。审核选项用于区分产物，不会提交申请或自动判断监管要求。
- 每个变体按平台、标识、环境、渠道、市场和审核类型独立管理资源版本与增量基线。请分别配置对应的发布源。任务日志及构建产物旁的 `.source.json` 记录来源，热更的来源记录保存在版本目录中。

玩法代码可导入内置模块读取当前变体。下面两个函数可放入已有的玩法模块。

```wang
import "BuildVariant.wang" as App;
@Version("1")
pub fn PlatformAppId()->string{return App.AppId();}
pub fn EnvironmentName()->string{return App.Environment();}
```

还可调用 `App.Id()`、`ApplicationId()`、`Brand()`、`Channel()`、`Market()`、`Review()` 和 `Endpoint()`。所有值都可被客户端读取，切勿填写密钥。

### 注册和管理构建 Worker

默认桌面安装只带客户端。本机首包、热更和运行无需 Worker，打开编辑器不会启动构建服务。**管理 Worker → 复制 Agent 部署指引** 只把文字放入剪贴板。由你把指引交给构建机上的 Agent，编辑器不登录远程主机、不使用 SSH、不发送部署请求。

1. 在目标机上准备对应版本的 BlackEngine 源码、Wang Release 和目标平台工具链。将下例的 ID 替换为**原工程**的 applicationId，不是变体的包标识。无需预装游戏工程或配置 Git。目标机 Agent 在引擎源码根目录准备可执行文件，返回 `started=false` 和 SHA-256，准备阶段无需令牌，不启动服务或创建队列。

```powershell
pwsh -NoProfile -File ./tools/config-worker.ps1 -ApplicationId com.example.game -PrepareOnly
```

2. 需要接收构建任务时，在构建机进程环境设置 `BLACKENGINE_WORKER_TOKEN`，使用 24–128 位随机字母、数字或 `._~-`。通过本机密钥管理器提供令牌，不要将密钥粘贴到 Agent 对话中。显式运行以下命令，结束前台进程即可停止服务。

```powershell
pwsh -NoProfile -File ./tools/config-worker.ps1 -ApplicationId com.example.game -Port 6572
```

3. 服务只监听 127.0.0.1。跨机连接使用构建机上已有的受控 HTTPS 反向代理。编辑器所在机器用 `BLACKENGINE_WORKER_BUILDER_TOKEN` 提供同一令牌，然后启动编辑器。此处以注册名 `builder` 为例。
4. 在 **管理 Worker** 填入 `builder` 和 HTTPS 服务地址。同机测试时可填写 `http://127.0.0.1:6572`。注册名以小写字母开头，最多 31 位，仅支持小写字母、数字和下划线。注册记录保存在用户目录的 `.blackengine/workers/`，仅含地址，凭据不写入工程。注册不会连接服务器，移除注册也不会卸载目标机上的程序。
5. 点击左侧构建节点切换到 Worker，使用 **诊断与刷新** 获取平台、版本、队列和热更历史。返回构建后可提交首包或热更。任务按顺序运行，默认超时 1800 秒。暂停队列只阻止新任务启动。可查看状态和日志，取消排队中或运行中的任务，重新排队或下载并校验 ZIP。重复提交已成功的热更须提高版本号。单个 ZIP 上限 128 MiB。

Worker 一次绑定一个工程。可继续用 `-Project` 绑定已有工程副本。新客户端对两种方式都自动同步，不会在不支持同步的旧服务上静默构建旧文件。任务、产物和用于增量与重试的对象缓存保存在构建机的 `.blackengine/config-worker/<applicationId>/`，可用 `-StateDirectory` 指定项目外目录。令牌持有人可以同步代码、触发构建、管理队列和下载产物，应限制给可信人员。

## 移动端导出

保存可信的 Demo2D / Demo3D 玩法工程，打开 **文件 → 平台构建设置**。选择平台只切换设置，不执行项目代码。Play 的运行方式由工程类型决定。

- **Android**：选 APK → Build APK，或 App Bundle → Build App Bundle。两者为开发签名，包含 arm64-v8a 和 x86_64。AAB 不能直接安装。切换到其他平台再回来时，保留本次会话的格式。
- **iOS**：Export iOS Project 生成未签名的 BlackEngine-iOS.zip，在 Mac 上用 XcodeGen 与 Xcode 构建，不是 IPA。
- 成功后在同一页点 **Copy export path** 获取目录。三种格式分别保留上次成功路径。不会自动安装、发布或修改 Windows 图形接口。详见[移动端构建与复验](../../BlackEngine/docs/mobile-post-volume.md)。

## 浏览器与小游戏导出

打开 Build Settings，选择 **Web (WebGPU)** → **Export Web**。支持 Demo2D 和 Demo3D 玩法工程，导出到新的 `build/web-<id>`。通过 HTTPS 或 localhost 打开该目录的 index.html。切换目标不会启动游戏，也不会改变 Windows 图形接口。3D 单人 Play 使用本机编辑器视口。

微信和抖音小游戏单独导出，只支持 Demo2D。三个目标均不会自动发布。成功后回到对应页可查看上次导出目录，点击 **Copy export path** 复制完整路径。记录仅保留在本次会话，各平台独立；失败不会覆盖上次成功记录。

## 后处理

停止 Play，打开 **Project Settings → Post Processing**。Mono 设为黑白，Cinema 同时调整辉光、色调映射、亮度、对比度、饱和度和暗角。预设会重置全部数值。可点数字输入，Enter 确认；拖动滑块，松开后记为一次修改，Esc 取消。Ctrl+Z / Ctrl+Y 撤销和重做。Ctrl+S 保存到工程的 `assets/post.json`。若文件已被外部改动，先保留草稿，确认后点两次 Reload 放弃本地改动。

保存后，下次启动 Windows 游戏或重新构建 Windows、Android、iOS 源码包、Web 及小游戏时生效。不会改变 Scene 或静态预览。Windows 运行时在 Frame Debugger 里选中 Post FX，可与前一行对照。详见[渲染顺序与数值范围](../../BlackEngine/docs/windows-post-volume.md)。

## Performance Debugger

以下性能调试步骤仅适用于支持该协议的嵌入式 Windows 玩家。使用编辑器视口的 3D 单人 Play 见[对象快捷键](#对象快捷键)。启动嵌入式玩家后，按 **Ctrl+7**（或 Window → Performance Debugger）打开。也可在 Project 标签栏右侧的 **⋮** 菜单选择 Performance，或 Game → Stats → Performance。它显示当前嵌入式 Windows 玩家的数据，不是编辑器重绘耗时。旧引擎未提供数据时请更新引擎并重新 Play。

- 浅蓝折线是两次成功呈现的时间间隔，黄线是 60 Hz 参考值。**Slowest** 选中保留范围内间隔最长的一帧。首帧没有上一次呈现，所以没有间隔。切后台、窗口遮挡和断点都可能拉长间隔。
- 蓝柱是主线程经过的时间。下面分为输入与宿主、模拟、准备、绘制和呈现调用。CPU 时间包括这些阶段内的等待，不算帧尾限帧等待，**不是 GPU 执行时间**。绿色曲线是进程私有内存，约每半秒更新一次，不是显存或单帧分配。
- 橙色点是 GPU 从清屏到最后一批绘制的耗时，不含呈现。WGL 和 D3D12 的时间戳会延迟返回；实时模式显示最近有结果的帧号，选帧后只显示该帧。没有结果时显示「—」。
- 点击曲线、绘制事件或 **Hold** 可冻结最近 256 帧，游戏仍然继续。← / →、Home / End 切帧，↑ / ↓ 切绘制事件。短面板可滚动。**Resume** 恢复采样，覆盖期间丢失的帧会计为 Skipped。Stop 后保留历史，下次单人 Play 重新采集。
- **Frame Debugger** 按玩家后端的固定提交顺序列出清除、精灵或网格主批、实际存在的粒子批、可选后处理和呈现。选中行查看调用、拓扑和实例数。Steps 是挂载后送给玩法的逻辑步数，不是保存的关卡进度。它按批次调试，不拆分同一批里的对象。
- **Replay** 从最近有 GPU 数据的帧（或手动选中的帧）开始。游戏模拟停在当前状态，Game 窗口用当时的绘制参数重画选中帧。点清屏、主批、粒子或呈现，或用 ↑ / ↓ 查看累积效果。没有粒子就跳过这一项。**Exit**、Esc 或离开面板后，恢复进入前的播放或暂停状态，不会把关卡倒退到历史帧。
- **Hold 不保留玩家中的绘制数据**。超过 256 帧、资源已更换或窗口尺寸变化时，回放可能失效。恢复实时后重新选帧即可。Stats 仍统计回放时的实际呈现，时间线不记录回放帧。

复验：`pwsh -NoProfile -File tests/perf_ui.ps1`（本机 Windows x64，独立临时工程）。分别对 WGL 2D、D3D12 3D 采集 120 个连续呈现间隔，重开检查延迟 GPU 结果、逐批像素、重复回放和恢复，保留原始像素、帧间隔及交互日志。见 [Player 协议](../../BlackEngine/docs/player-transport.md)。

## 字体与 Project

首次打开默认英文。点顶部 **中文 / EN** 切换；**Edit → Font** 切换 BlackEngine Sans（黑体）与 BlackEngine Serif（宋体）。选择保存在当前用户的 `BlackEngine-Editor.ini`，不改变工程设置。两种字体均为基于 Noto SC 的改名字族，保留原字形、版权和 OFL 文本。编辑器从已锁定的 `wang-gui` 包缓存读取[字体与许可说明](https://github.com/neko233-com/wang-gui/blob/v0.4.0/fonts/private/README.md)。游戏 [BEF1 字库](../../docs/font-cook.md) 单独使用引擎的 `assets/fonts`。

Editor 自绘区只使用随包的 TTF。Windows 进程私有注册后按字形索引光栅化并缓存 GPU 纹理，不使用系统字库补字。首选字体启动加载失败时尝试内置 Sans，两者都不可用则提示修复。切换失败保留原字体。非覆盖字符可能显示缺字框；系统标题栏、系统对话框和运行中的游戏不属于 Editor 自绘区。

按 **Ctrl+5** 打开 Project。绿色列显示文件逻辑大小和目录递归总量，1024 进位。**…** 正在统计，**~** 仅部分可读，**—** 无可用大小。每次递归处理至多 32 步，目标 2 ms 后让出，轮次结束后 2 秒复查。首层枚举为同步操作，最多 4096 项，慢盘和超大目录仍可能延迟；这不是磁盘占用分析器。详见 [统计上限和验证](browser.md)。

### 录制教学视频

1. 打开工程，先调好窗口大小和布局。点右上角 **录制视频**。
2. 演示 Agent 操作或讲解制作流程时，选择 **录制整个编辑器窗口**。视频包含场景、游戏预览、层级、检查器、项目、控制台以及主窗口内的菜单和弹窗。白色指针和黄色点击圈能帮助观众跟上操作。录制前请检查画面中是否有不便公开的文件名、路径或日志。
3. 只需要画面时，选择 **仅录制场景视图** 或 **仅录制游戏视图**。这两个范围按当前布局裁切，跳过主窗口的菜单、弹窗和教学指针。
4. 右上角的红色区域显示录制目标和时长。点它或按 **F12** 停止。再打开 **录制视频**，可在文件夹中定位上次录制，或复制视频路径。

文件为无声 H.264 MP4，按实际操作时间写入，静止时保留停留时长。文件保存在用户目录，工程文件和导出包都不包含这些视频。macOS 默认目录为 `~/Library/Application Support/BlackEngine/Editor/Recordings`，Windows 使用 `%LOCALAPPDATA%\BlackEngine\Editor\Recordings`。

整窗指主窗口的客户区，不含系统标题栏、桌面、其他应用、系统对话框或独立的 code 等窗口。不会采集麦克风、系统声音或键盘文本日志。录制不会启动游戏。Game 录制支持编辑器内绘制的预览，Windows 原生嵌入玩家使用独立表面，启动时会结束整窗或 Game 录制。

编码尺寸固定，宽高为奇数时从右侧或底部去掉一个像素。录制目标隐藏、编码尺寸改变或正常退出时，编辑器会结束录制并保存已有片段。上限为每边 4096 像素且总计 8,847,360 像素。系统编码器适用于 macOS arm64 和 Windows x64，其他平台会明确提示不可用。

源码验收可执行 `pwsh -NoProfile -File ./tools/be.ps1 unit recording journal toolbar game_aspects game_frames`，再运行 `pwsh -NoProfile -File ./editor/tests/recording.ps1`。后者在临时 3D 工程内操作真实窗口、新建立方体并撤销，检查三种范围和场景原文，保留 MP4 和 PNG 到 `build/shots/recording-*`。

### code 脚本与文档

选 **窗口 → code** 或按 **Ctrl+6** 打开独立窗口。Project 单击选中脚本，双击或 Enter 在 code 里打开。没有选中脚本时，第一次打开默认显示 `src/main.wang`。之后重用同一个窗口，各标签独立保留光标、选择和撤销记录。左侧列出项目脚本，点击下方的函数或类型跳转到声明。

右侧可以切换 **Wang** 和 **BlackEngine**，搜索两个分类的条目、示例和 API 名称。例如在 `src/gameplay.wang` 中把光标放在 `frame` 上按 **Ctrl+Q**，查看对应模板的帧数据。点顶部 **文档** 可收起或展开侧栏。帮助随编辑器编译，可以离线查看。

| 操作 | code 窗口快捷键 |
|---|---|
| 按文件名筛选、切换标签、关闭当前标签 | Ctrl+Shift+N、Ctrl+Tab / Ctrl+Shift+Tab、Ctrl+W |
| 查找、下一个匹配、替换一次、跳行 | Ctrl+F、F3、Ctrl+R、Ctrl+G |
| 跳到已打开脚本中的同名声明、快速文档 | Ctrl+B 或 Ctrl+单击、Ctrl+Q 或 F1 |
| 按前缀补全已打开的声明和帮助词条 | Ctrl+Space，↑ / ↓ 选择，Enter 或 Tab 接受，Esc 取消 |
| 复制选区或当前行、删除行、切换行注释 | Ctrl+D、Ctrl+Y、Ctrl+/ |
| 缩进、取消缩进、按词移动 | Tab、Shift+Tab、Ctrl+← / → |
| 撤销、重做、保存当前脚本 | Ctrl+Z、Ctrl+Shift+Z、Ctrl+S |

查找区分大小写，到文件末尾后从开头继续。替换时先确认搜索词，再输入替换内容并按 Enter。导航和补全按名称匹配，不做类型推断。快捷键只作用于 code，场景窗口仍用 Ctrl+Y 重做。macOS 也可用系统未占用的 Command 组合键。

最多同时打开 12 个标签。支持项目 `src/`、`assets/` 和 `Editor/` 下已有的普通 UTF-8 `.wang` 文件，单文件上限 256 KiB。首次保存确认的写入授权仅在本次 code 窗口有效。打开和浏览不会编译或运行脚本。如果已手动启动受信任的代码热更，保存可能触发该会话的编译和执行。

保存会核对磁盘原文。遇到外部修改，先复制需要保留的内容，再点 **重新载入**，确认放弃旧草稿后手工合并。关闭标签或退出时会拦截未保存的修改。用 Esc 取消关闭即可回到编辑区。

### Project 与外部编辑器

- 宽栏左侧是目录树。窄栏点路径右端的**文件夹图标**在目录树和全宽列表间切换。树中可用 ↑、↓、Home、End、PgUp、PgDn 移动，Enter 进入，Esc 返回文件列表。点上箭头或在非输入状态按 Backspace 回到上级。Ctrl+F 搜当前目录，视图按钮切换列表、网格和大图。
- 单击脚本或配置文件只选中。双击或按 Enter 激活目录、导入器或文档。新工程启动场景是 `assets/main.scene`，旧工程按原清单读取。`.scene` 可在 Project 内只读预览，不会因此替换当前场景。Wang 默认在 code 中打开。Windows 上可按 Shift+Enter 或点 code 中的 **外部打开**。JSON（包括 `.texture.json`）、TOML、其他代码、着色器和文本文件沿用外部编辑器。
- **编辑器选择**：优先使用当前 Windows 用户绑定的程序，否则依次查找 VS Code 和 Rider。Rider 按能识别的 `RD-` 构建号选择较新版。找不到时弹出文件选择器；可在 Project / Console 右侧的 **⋮** 菜单中重新绑定 IDE。
- 选择工程目录外、本机固定磁盘上的可信可执行文件，例如 `Code.exe`、`rider64.exe` 或 `notepad++.exe`。只接受支持的程序名和普通文件，拒绝链接、盘符别名等不满足路径检查的目标。绑定保存在当前用户偏好中，不写入工程。编辑器不从项目或 PATH 搜索命令，也不通过系统文件关联启动脚本。
- 每次只传入选中的文件，不传工程目录。状态栏“已发送到编辑器”表示启动请求成功，不表示 IDE 已显示该文件或完成保存。外部编辑后若出现磁盘冲突，请先保留本地草稿再合并。

## 工作区与焦点

Windows 默认最大化启动。双击 Scene、Game、Hierarchy、Inspector 或 Project 等停靠标签可临时放大该区域；Shift+Space 以鼠标下的面板为准，Esc 在退出菜单、输入或拖动后还原。拖动面板边界调节尺寸，Window → Reset Layout 还原。详见[操作链检查表](workspace-interaction-audit.md)。

### 工作区布局

右上 **Layout** 或 **Window → Workspace Layout…** 打开搜索菜单，输入关键词后用 ↑、↓ 和 Enter，也可用鼠标。右侧小图按当前窗口尺寸预览各面板占比。Esc 关闭菜单而不应用。

- **2 by 3** 是没有有效本机布局记录时的默认值，也是 **Window → Reset Layout** 的目标。左上 Scene、左下 Game 等高；右侧依次为 Hierarchy、Project / Console / Agent 和 Inspector。以 3840 × 2088 客户区为例，四列宽 1668、758、548、856 像素，分隔线共占 10 像素。Project 和 Console 常驻，Agent、Performance 和 IDE 通过右侧 **⋮** 访问；扣除 Inspector 后不足 992 像素时，Hierarchy 和 Project 共用一列，上下排列。
- **Default / Tabbed** 是经典标签页布局，不是启动默认值。在 3840 × 2088 客户区，左侧 Hierarchy 宽 722 像素，Inspector 宽 900 像素，底部停靠区分配 790 像素（含分隔线和状态栏）。**Scene**、**Review**、**Inspect** 分别在经典布局中扩大视口、底部面板或 Inspector。旧布局不会自动切换；手动尺寸仍按保存时的客户区比例缩放，未匹配预设时显示 **Custom**。
- 拖动分隔线调整可用区域。2 by 3 中横线调整 Scene 与 Game 的高度；经典布局中横线调整底部停靠区。松开自动记住尺寸。按 Esc、失焦、失去捕获或中途改变窗口大小会取消本次拖动。 2 by 3 的 Hierarchy 与 Project 之间可以单独拖动，中间两栏按可用空间的比例保存。
- **Save layout to 1–3** 将当前尺寸另存为独立快照。已有内容的槽位显示 **Overwrite**，选择后直接覆盖；**Load layout** 恢复。重置布局不删除快照。Shift+Space 的临时放大不保存。 在已保存的载入项上右击或按 Delete 可打开删除确认，默认取消。
- Windows 按用户和工程路径隔离偏好。按初始客户区尺寸缩放，临时缩小窗口不会改写记录。如果另一窗口已经保存新版本，当前窗口继续使用本次选择并提示仅本次生效，重开工程可载入最新版本。布局不进入场景、撤销历史或打包内容。

目前保存固定停靠方式和尺寸，不保存任意浮窗、标签排列、运行中玩家或账号。经典布局记录仍可读；保存了分屏布局或含分屏的快照后使用 BEL2；自定义中间分栏时使用 BEL3。

### Game 主相机

3D 工程停止播放时，Game 默认按当前场景的 camera 成像。从 **Gizmos ▾ → Slot preview** 可切回旧的固定斜视图。**Gizmos ▾ → Camera guides in Scene** 在 Scene 显示主相机、朝向和目标距离处的取景框，不影响拾取。Game 的 Gizmos 和 Scene 的显隐互不干扰。

在 Game 工具条点 **Gizmos ▾ → Edit camera…**，修改位置、目标和垂直视角（1–175°，或点 30 / 45 / 60 / 90°）。坐标在 ±10000 内，视线不能与世界 Y 轴平行。Tab 切换字段，Esc 取消当前输入，Ctrl+Z / Ctrl+Y 撤销重做，Ctrl+S 保存场景。透视 Scene 中点 **Align to Scene View**，将位置、方向和纵向视角一次写入草稿，沿用原目标距离；一次撤销可还原。

静态画面跟随当前 Game 区域、横竖屏与缩放。Gameplay 的竖屏使用玩家的保宽规则。Scene 与 Game 画幅不同，视野边界也会不同。活动角色仍按编辑槽位摆放，不运行脚本，不模拟角色出生点、运行时跟随、动画或后处理。用 Play 检查实际表现。复验：`pwsh -NoProfile -File tests/shot_ui.ps1`。

### Scene 镜头与导航

每次打开工程，3D Scene 默认使用 **Persp（透视）** 和 **Natural** 镜头。点 **Persp** 切到 **Ortho（正交）**，再点可切回；也可按小键盘 **5**。切换工作区焦点或重置视角不会覆盖本次手动选择。Demo2D 玩法工程仍显示精灵图集，不提供 3D 投影切换。若透视下边缘物体显得过宽，先试 **Natural**，还想减弱近大远小就选 **Long**。从 Scene 工具栏右侧相机图标切换；窄视口可用 **Gizmos → Camera lens…**。

| 透视镜头 | 视角约束 | 适用情况 |
| --- | --- | --- |
| Natural / 自然（默认） | 水平最多 62°，垂直最多 45° | 日常摆放，避免超宽视口把水平视角拉得过大 |
| Long / 长焦 | 水平最多 42°，垂直最多 30° | 比较物体轮廓、对齐远近物体 |
| Classic / 经典 | 沿用旧版固定垂直视角，水平视角随宽高比变化 | 对照旧版场景构图 |

前两种镜头按 **Scene 可绘制区域** 的宽高选择更严格的约束，并非同时达到两个角度。切换时保持焦点平面的比例。正交下镜头选项不改变画面；拖动期间不能切镜头。**Gizmos** 可分别开关场景网格与槽位标签；隐藏标签也移除其点击区，不隐藏几何体。关网格不会关吸附。**Reset** 保留当前投影、镜头、网格和标签选项。编辑镜头不写入场景或游戏相机。

单击几何选中，空白取消，选中项在 Hierarchy 和 Inspector 同步。滚轮以指针为锚点；按住右键拖动观察，WASD 移动，Q/E 升降，Shift 加速。Alt+左键环绕，Alt+右键拉近拉远，中键平移。透视下右键原地转向，W/S 沿视线前进后退，按住右键滚轮每 4 格调速一倍，Esc 撤销本次漫游和调速。方向键步进，F 聚焦，Shift+F 锁定跟随选中对象。地面网格跟随视口分层，接近地平线淡出。

Windows 验证：`pwsh -NoProfile -File tests/layout_ui.ps1 -SceneOnly` 检查首帧与显式 Natural 镜头的画面一致；`pwsh -NoProfile -File tests/shot_ui.ps1` 检查切换投影、重置和重新打开后 Game 不受影响；`pwsh -NoProfile -File tests/perspective.ps1` 检查 WGL 深度、透视选取、轴柄与地平线；`pwsh -NoProfile -File tests/grid.ps1` 检查正交 4K 网格。相机导航结束不改变选中项或层级滚动。
Hierarchy 有焦点时 Ctrl+F 筛选，F2 改名、Ctrl+D 复制、Delete 删除。Ctrl+3 只把焦点移到 Inspector，不自动选中对象、展开组件或进入编辑。单击字段开始编辑，Tab / Shift+Tab 在字段间移动，Enter 应用，Esc 取消。保存前改动留在内存。

## 移动手柄

在 3D Scene 选中物体，按 **W**。正交和透视下都能使用。操作参考 [Unity 7 移动手柄](https://docs.unity.com/en-us/engine/7000.0/manual/working-with-scenes/scenes-manage-gameobjects/positioning-game-objects)。

- 拖箭头只改一轴，拖方块同时改两轴。方块颜色表示**不动的轴**：蓝色 XY、绿色 XZ、红色 YZ。悬停显示金色和状态提示。看不到某个方块时，稍微转动视角；几乎侧对镜头的平面不可拖。
- 点 **Global / Local** 或按 **X** 切换移动方向。Global 默认沿世界轴。Local 使用当前活动物体的朝向，包含从父级继承的三轴旋转。例如要把一排旋转过的货架向前移，选中整排，最后选中朝向正确的货架，再沿 Local 的 Z 箭头拖动。所有选中根节点移动相同的世界距离，子节点不会移动两次。
- 普通拖中心保留原来的自由移动。在按下鼠标前按住 **Shift** 拖中心，物体沿平行于屏幕的平面移动；途中松开 Shift 不会改变平面。超出坐标范围的受约束移动不截断单个分量，而是回到起点。
- 方向切换只影响本次会话的移动工具，不改场景或撤销记录。相机 Reset 保留选择。旋转仍绕 Y，缩放仍沿局部轴。输入文字和 Ctrl+X 剪切不切换方向。

## 网格与吸附

3D Scene 正交和透视共用同一组设置。点击 **Snap** 或按 `\` 开关移动时自动对齐。点旁边的数值可搜索操作或参数，比如英文模式下搜 `Move 0.5`，再按 Enter。高亮标记的是当前值，默认移动 1、旋转 15°、缩放 0.1。相机 Reset 不会改这些值；在菜单选 Reset snapping 或重启可恢复默认。

| 操作 | 结果 |
| --- | --- |
| W 拖动，Snap 关闭 | 默认自由移动；按 Ctrl 改为从原坐标起算步长。例如从 X=0.3 移动一格到 1.3。 |
| W 拖动，Snap 开启 | Global 对齐所拖动的世界轴；Local 轴和方块、Shift 拖中心按各自平面或轴上的相对位移取步长。按 Ctrl 暂停吸附。多选保持相对间距。 |
| E 或 R 拖动并按 Ctrl | 按角度增量绕 Y 旋转，或按原尺寸的比例增量缩放。0.1 表示每档为原尺寸的 10%。 |
| `Ctrl+[` / `Ctrl+]` | 移动步长减半 / 加倍，范围 0.0625 到 16。远处网格会省略过密线条，不改变实际吸附精度。 |
| `Ctrl+\` 或 Push All | 每个选中对象分别对齐到最近网格点，可能改变间距；Push X / Y / Z 只改一个轴。 |

Ctrl 可以在拖动中按下或松开，最后一次释放鼠标时的状态决定提交值。Ctrl 单击不拖动仍切换选择。Esc 取消；一次组变换只产生一步撤销，Ctrl+S 才写入场景。角色槽位的视觉偏移不写入文件。这里只支持世界网格和现有手柄，不支持任意网格朝向或顶点吸附。

交互参考 [Unity 7 增量变换](https://docs.unity.com/en-us/engine/7000.0/manual/working-with-scenes/scenes-manage-gameobjects/grid-snapping/snap-increments) 和 [网格快捷键](https://docs.unity.com/en-us/engine/7000.0/manual/working-with-scenes/scenes-manage-gameobjects/grid-snapping/grid-shortcuts)。以上为 BlackEngine Windows 的实际绑定。

回归：`pwsh -NoProfile -File tests/snapping_ui.ps1` 使用独立窗口消息、GPU 像素对比、撤销重做与新进程重开。追加 `-Players` 对同一个临时工程并行生成 Windows D3D12、Android、Web、iOS 源码包，逐包核对 main.scene 烘焙数据，再检查 90 个顶点携带的原点和角色绑定。此选项不会安装应用。

同一条 `-Players` 回归还会切换到 night 资源组再导出一次，读取每个包的默认场景和额外的主场景，要求前者是 night、后者与第一次打包的 main 逐字节相同。这是工程打包约束，和业务工具栏是否注册场景按钮无关。

## 启用与停用

停止播放，回到 3D Scene。选中一行或多行，点击 Inspector 名称左侧的复选框，或在 Hierarchy 右键选择 **Toggle Active State**（Shift+Alt+A）。系统输入法如果占用了组合键，可直接用复选框。Ctrl+Z / Ctrl+Y 撤销、重做，Ctrl+S 保存。

| 想做什么 | 操作及影响 |
| --- | --- |
| 让整组不参与打包 | 仅取消勾选父级，子级自己的开关不会被改写。重新勾选父级后，原本停用的子级仍然停用 |
| 判断子级是否真的启用 | 勾选表示本地启用。如果父链中有节点停用，子级名称变灰，Inspector 提示 Inactive parent，该行仍可选择和编辑 |
| 批量修改 | 本地开关不一致时复选框显示横线。点击将所选行全部启用，再点全部停用。不会自动改写未选中的后代 |
| 只在编辑器隐藏 | 按 H 或点眼睛。临时显示全部、隔离都不能让停用网格重新出现，不改变本地开关 |

与 [Unity 7 的对象停用操作](https://docs.unity.com/en-us/engine/7000.0/manual/working-with-gameobjects/gameobject-fundamentals/deactivating-game-objects) 对应的是上述编辑行为。源文件 `assets/main.scene` 中只有可选的 `"active":false` 或 `true`，省略默认启用；不要写派生值 `activeInHierarchy`。停用的几何不进入 Scene 拾取、Game 槽位预览或打包网格，保存后重新构建或发布资源才改变对应玩家的内容。这不是运行时 SetActive API，也不会停止自定义代码。

停用节点仍保留 GLB 引用，需要合法资源。重新启用超出网格预算时不改写场景或历史。全部网格停用可保存草稿，但不能构建空场景。内置对象菜单按可用高度显示更多行，搜索和翻页仍可用；业务工具栏下拉保留原虚拟列表。

## 层级与对象

### 对象快捷键

在 3D 工程的 **Game 预览或单人 Play** 里按住 Ctrl。左键选中指针下最前面的 3D 网格，即使上方盖着 UI 也能选到。右键选中最上层 UI，在同一点重复点击可逐层轮选。移到新位置从最上层开始。空白处保留原选择。Hierarchy 会展开父级并定位到对象，Inspector 同步显示组件。独立的 Canvas 设计器也支持 Ctrl+右键轮选。Scene 视口仍保留 Ctrl 多选和穿透菜单。

保存 3D 玩法工程后按 **Ctrl+P**，首次运行时确认信任。独立 Wang 进程执行已保存的 gameplay，编辑器收到角色位置、旋转、隐藏状态和镜头角度后绘制 Game。点击、暂停和单步都按最后显示的画面选取。Inspector 的“运行位置”或“画布位置”显示预览位置，Transform 保留源文件中的局部值。Ctrl 点击不推进模拟、不触发游戏动作，也不产生撤销记录。停止后保留所选对象，恢复编辑时的画面。

这个单人 3D 路径使用编辑器的 OpenGL 视口，支持场景对象、绑定到角色槽的 UI 和[运行时实例](#运行时实例)。当前支持 WASD、Q/E、空格和 R。修改玩法代码后需停止再播放。独立 Windows 玩家提供的音频、手柄、后处理、热重载和帧调试未接入此路径。双开、2D 精灵和绕过对象系统直接绘制的像素不参与这套拾取。发布版不含快捷键和编辑器玩法进程。

在 Hierarchy、Scene、Game 或对象 Inspector 有焦点时，按 Shift 加主键盘上的对应键。编辑文本或搜索时不会触发。

| 键 | 创建模板 |
| --- | --- |
| 反引号 | GameObject，只带 RectTransform |
| 1 | _Text，带 Text |
| 2 | Image |
| 3 | Button，带 Image 和 Button |
| 4 | RawImage |
| 5 | VirtualList，带 Image、ScrollRect 和 VirtualList，含 _Viewport 和 _Content 子级 |
| 6 | DateTimePicker，日期和时间 |
| 7 / 8 | DatePicker / TimePicker，分别只显示日期或时间 |
| 9 / 0 | Toggle 开关 / Slider 滑条 |
| - / = | ProgressBar 进度条 / HealthBar 血条 |
| [ | RectMask2D 矩形遮罩 |

新对象选中后，下一次创建会以它为父级。未选中时优先使用启用的 Canvas，找不到时建在根层级。父级有自转等不兼容变换时，编辑器会提示并改用根层级。一次 Ctrl+Z 撤销整次创建，Ctrl+Y 重做，Ctrl+S 写入场景。

按 **Ctrl+, → 对象快捷键**，可分别关闭选取和创建。例如把 Shift+6 的日期时间模板改为 `购买=Image+Button+ShopAction`，保存后该键会创建名为“购买”的按钮，并附上 ShopAction 类型名。填 `-` 禁用单键，点“重置”恢复默认。将 `Editor/project-settings.json` 纳入版本控制即可共享设置。首次保存需要确认信任项目。

模板自动补入 RectTransform。组件名区分大小写，以英文字母或下划线开头，后续可含数字。每个模板限 96 字符，最多 12 个组件，含 RectTransform。不能重复组件，Text、Image、RawImage 只能选一个。Button 需要 Image，VirtualList 需要 ScrollRect。已授权的 Wang 编辑器扩展可从所选对象上下文的 `ui` 数组读取类型名。添加类型名不会加载项目脚本。

创建仅在编辑模式生效。RawImage 显示默认色块，VirtualList 创建带遮罩的列表结构，业务数据和交互需由项目绑定。生成的 3D 网格包不包含这层编辑器 UI。用 `pwsh -NoProfile -File ./editor/tests/quick-keys.ps1` 在一次性工程中验证并保留截图。

### 日期、时间和数值输入

在 Game 内普通左击控件进行交互，Ctrl+右键仍用于选中。日历按系统语言显示简中、繁中或英语。左右单箭头切月，双箭头切年，Page Up / Page Down 切月，上下键调整分钟。Enter 确认，Esc 或点击面板外取消。日期以本地公历、24 小时制显示，首次打开时使用本机时间。静态预览中的试填值不写回场景。

在运行时用 `session.objects.Spawn("Start","DateTimePicker",0)` 创建，调用 `session.objects.Get(handle).SetValue(202402281530)` 初始化。用户确认后，下一次玩法采样用 `Value()` 读取 `YYYYMMDDhhmm`。Toggle 为 0 或 1，Slider 为 0 到 100，点击轨道设值。暂停时输入会等待单步或继续播放。

### 手工拼装 UI 预制体

预制体工作区从左到右为 Scene / Game、Hierarchy、Project 和 Inspector。三个分隔条可拖动，Window 菜单可重置。切换 Game 只测试画布绘制与按钮命中，不启动项目代码。

在 Project 点 **+ Create → UI / Prefab…**，或双击项目中已有的 `.prefab.canvas`。单击只预览。旧画布先启用稳定 ID。右键层级对象即可创建子控件，Button 自动带 Text 子对象。按 T 使用矩形工具，按 Q 平移，按 F 聚焦。用方向键在层级浏览，F2 重命名。拖到行中间改变父级，在行间重新排序，保留分支 UID 和画布位置。

点击 Inspector 中 **Rect Transform** 的方形图标打开 Unity 风格 Anchor Presets 弹窗。普通点击只改锚点，按住 Shift 同时调整轴心，按住 Alt 同时对齐，按住两者则同时修改位置和轴心。行列标题只修改单轴。双击、Esc 或点击外部关闭。Pos X / Pos Y 相对父级锚点，Y 向上，拉伸时还可分别编辑四边。Pos Z 表示局部深度。Inspector 顶部 All / Rect Transform / Component / AutoReferenceComp / Canvas 标签切换分组；可选默认启用的 **AutoReferenceComp** 通过 V2 表头的 `ar1|` 持久化稳定 UID → 别名绑定，支持重建、增量收集、同步名称、排序、拖放分配、定位与复制 Wang 引用。选择 Component → RectMask2D 会把绘制和点击限制在遮罩内。

- 拖动分支到 Project，输入 1 至 48 个字符，确认保存为新预制体。已有文件不会被覆盖。预制体模式可按 Ctrl+S 保存，也可手动开启自动保存。
- 把预制体拖到画布或层级父节点，或选中资源再点「插入」。双击资源编辑源文件，左上角可返回上一级。每次生成独立副本和新 UID，支持整次撤销。源文件后续修改不会覆盖副本。见[制作流程](../../docs/canvas-assets.md)。
- **图片** 接受项目内的 PNG，**3D 模型** 接受 OBJ 或 GLB。在路径框输入以 `assets/` 开头的相对路径。设计器对 GLB 预览首个网格，按元素颜色着色。资源引用随预制体保留，跨项目使用时需要提供对应资源。
- 运行时以 `CanvasAddElement` 创建 `ModelView` 并调用 `sys.BindModel(id,view)`。用 `view.Orbit(yaw,pitch,distance)` 控制相机，直接修改模型或相机后调用 `view.Invalidate()`。软件画布和世界画布共用这一接口。旧版 Windows WGL 画布不支持贴图批次。

### 进度条和血条

按 Shift + - 创建进度条，按 Shift + = 创建血条。两者只显示数值，普通点击会传给下层控件，Ctrl + 右键仍可选中。空间 UI 设计器可在 BECANVAS2 画布里添加这两种元素，调整颜色、大小和百分比。

运行时可调用 `session.objects.Spawn("Loading","ProgressBar",0)`，再对对象调用 `SetValue(72)` 显示 72%。血条默认满血，剩余 25% 及以下变红。需要自定义上限、护盾或受伤残影时，在玩法文件顶部导入 `import "ui/ProgressBar.wang" as progress;`，保留每个角色的 `progress.Bar` 状态。

```wang
const id=session.objects.Spawn("HP","HealthBar",0);
const hp=session.objects.Get(id);
hp.Rect(420,24);
hp.Color(0x36cf91);
const bar=progress.New(true);
bar.segments=10;
bar.gap=3;
bar.warning=20;
bar.Set(840,1000);
bar.Set(580,1000);
bar.SetShield(120);
hp.Label(bar.Encode());
```

这里显示 580 点生命、120 点护盾和延伸到 840 的受伤残影。固定 tick 内调用 `bar.Step(8)` 让残影每次减少 8 点。数值或样式变化后再用 `hp.Label(bar.Encode())` 发布。调用 `hp.SetValue(n)` 会恢复简单百分比模式。

`direction` 为 0、1、2、3 时分别向右、左、上、下填充。`segments` 支持 1 至 64 段，`gap` 的单位是输出像素。`track`、`damage`、`armor`、`danger` 分别控制底色、残影、护盾和警戒色。护盾只占用剩余空间。大量血条可用 CanvasSystem 的 `CanvasAddElement` 创建，以元素的 `bar` 索引访问 `sys.bars`，直接更新数值，复用批绘制缓冲区。修改缓存世界画布的样式字段后调用 `surface.MarkDirty()`。

### 贴图生成器

打开 **工具 → 贴图生成器**，选择棋盘、网格、砖墙、条纹、噪声或径向渐变。分辨率支持 128、256、512 和 1024。点击色块输入六位十六进制 RGB 后按 Enter。种子影响砖块明暗和噪声。打开透明蒙版时，亮度转换为 Alpha，前景色保留。预览下方显示目标路径，点 **导出 PNG** 后确认创建。已存在的文件不会覆盖，导出后可在 Project 的 assets 中找到贴图。

### Debug 和技能指示器

Scene 的 **Gizmos** 菜单可单独开启所选物体的包围盒和局部轴。**调试绘制** 与单人 Play 的 **Debug** 按钮控制同一层。调试线默认开启，不参与拾取，也不依照场景深度遮挡。技能范围独立显示，排查问题时可以关掉调试线并保留技能范围。

打开 **工具 → 技能指示器**，可选圆形、圆环、扇形、直线。虚线圈代表施法距离，填色代表实际判定范围。点击网格瞄准，调整角度、宽度或内外半径。点 **显示到场景** 以当前选择的位置为起点预览，未选择时使用世界原点。预览仅本次会话有效。

在 `gameplay.wang` 导入下列模块，给 Session 添加 `debug:Debug.Batch;` 和 `aim:skill.Indicator;`，构造时使用 `debug:Debug.New(),aim:skill.New()`。编辑器单人 Play 和独立 Player 打包都会在临时目录提供内置模块，无需复制源文件。也可以把 `core/Debug.wang` 的导入别名改成 `Gizmos`。

```wang
import "core/Debug.wang" as Debug;
import "game/SkillIndicator.wang" as skill;
```

以下示例从原点向右前方瞄准。初始化时调用一次 `Configure`，在玩法帧中更新 `Aim`、`Draw` 和 `Contains`。

```wang
session.aim.Configure("cone",6.0,2.0,1.0,1.5,75.0);
if(session.aim.Aim(0.0,0.0,3.0,-2.0)){
    session.aim.Draw(session.debug,0.02,0x42caff);
    const inside=session.aim.Contains(2.0,-1.0);
}
Debug.DrawRay(session.debug,0.0,0.0,0.0,3.0,0.0,-2.0,0xffbc63,0);
```

每次 `gameplay.frame` 前清理上一帧的临时绘制。最后一个参数为寿命，0 只显示当前帧，正值按模拟 tick 消耗。暂停时不消耗 tick。每个会话最多保留 4096 条记录，超出后 `session.debug.dropped` 增加。

| 用途 | Debug 接口 |
| --- | --- |
| 屏幕消息 | `Log`、`LogWarning`、`LogError`、`Check`、`DrawScreenText` |
| 定位和路径 | `DrawLabel`、`DrawLine`、`DrawRay`、`DrawArrow`、`DrawAxes`、`DrawCross`、`DrawDashedLine`、`DrawPath`、`DrawGrid` |
| 形状 | `DrawCircle`、`DrawArc`、`DrawWireBox`、`DrawOrientedBox`、`DrawWireSphere`、`DrawCylinder`、`DrawCapsule`、`DrawCone`、`DrawFrustum` |
| 管理 | `Group` 指定后续记录的分组，`SetVisible` 控制显示，`ClearGroup` 移除该组。分组操作保留技能轮廓。 |

```wang
Debug.Group(session.debug,"targeting");
Debug.DrawLabel(session.debug,0.0,2.0,0.0,"Target",0xffcc66,0);
Debug.Check(session.debug,session.debug.dropped==0,"Draw limit reached",0);
Debug.Group(session.debug,"");
```

`Check` 只在条件为假时显示红字，玩法继续运行。坐标使用世界空间，屏幕文字使用相对视口左上角的像素。圆弧从 +Z 向 +X 按角度计量，旋转框和视锥的 yaw 用弧度。完整签名见 [Debug.wang](../../src/core/Debug.wang)。

### 不进入 Play 也能绘制 Gizmos

在工程根目录创建 `Editor/Gizmos.wang`，保存后打开 **Scene → Gizmos → 场景回调 OnDrawGizmos**。审查代码后点 **信任并预览 Gizmos**。只对本次打开的工程生效，打开工程、切换选区和构建不会自行启动脚本。再次点击菜单项会停止回调。代码编辑器中搜索 `OnDrawGizmos` 可查看示例。

```wang
import "core/Gizmos.wang" as G;
@Version("1")

pub fn OnDrawGizmos(g:G.Context){
    if(g.name=="Spawn"){
        G.DrawCircle(g.batch,g.x,g.y,g.z,2.0,0x44ddff,0);
        g.LocalLine(0.0,0.0,0.0,0.0,1.5,0.0,0x44ddff);
    }
}

pub fn OnDrawGizmosSelected(g:G.Context){
    G.DrawWireSphere(g.batch,g.x,g.y,g.z,1.0,0xffad37,0);
    G.DrawLabel(g.batch,g.x,g.y+1.2,g.z,g.name,0xffad37,0);
}
```

两个函数都可单独定义。每次刷新，对层级中生效、没有隐藏的 3D 对象先调用 `OnDrawGizmos`，对当前选区内的每个对象再调用 `OnDrawGizmosSelected`。可以按 `g.id`（字符串）、`g.name`、`g.kind` 或 `g.layer` 过滤。UI 和隐藏对象不参与。编辑器传入对象快照，不会创建玩法 Session、推进物理或修改场景。工程脚本仍是本机代码，只运行可信项目。

- `g.x/y/z` 是世界位置，`g.sx/sy/sz` 是世界缩放。局部线段用 `g.LocalLine`，或用 `g.WorldX/WorldY/WorldZ` 将局部点转为世界坐标。拖动时会采样当前视图的变换。
- `g.selected` 表示精确选中，`g.frame` 和 `g.milliseconds` 分别是预览采样序号和启动后的毫秒数。预览约每秒更新 30 次，每次清空再绘制。不要跨对象保存复用的 `g`。
- 保存入口脚本后自动重载。**调试绘制 Debug** 控制显示，关闭 **场景回调** 可终止进程。选择框与局部轴开关独立。
- 没有 `Editor/Gizmos.wang` 时，可把同样的公开函数写进 `src/gameplay.wang`，也可沿用 `import "core/Debug.wang" as Debug;` 和 `Debug.Context`。一次预览只使用确认时显示的入口，切换入口需重新启用。建议把专用辅助函数和依赖留在编辑器文件中。开发包和正式包都自动排除这两个 Scene 回调，无需条件编译。

### 独立 3D Player

默认发布构建会移除对内置 Debug 模块的直接绘制、分组、屏幕日志和检查语句，包括实参求值。不要把修改玩法状态的代码放进这些参数。可以用 `Debug.Enabled()` 跳过昂贵的调试数据准备。正式包保留技能指示器、场景 UI 和 `objects:go.World` 中的动态 UI。Ctrl 拾取、Hierarchy、Inspector 和编辑手柄仅在编辑器可用。

以下命令可在 macOS 上对同一份工程分别打正式包和开发包。其他目标替换平台名。开发包显式使用 `-Development`。

```powershell
pwsh -NoProfile -File ./tools/player.ps1 macos -Project ./MyGame -OutDir ./build/game
pwsh -NoProfile -File ./tools/player.ps1 macos -Project ./MyGame -OutDir ./build/game-dev -Development
```

普通点击或触摸可操作开关、滑条和日期时间选择器。动态 Button 的 `Value()` 点击后为 1，处理后可用 `SetValue(0)` 复位，按钮标题保持原样。静态控件状态由当前会话持有。技能线按游戏相机投影，覆盖场景颜色，不参与深度测试。macOS 上运行 `pwsh -NoProfile -File ./tools/test-player-hud.ps1` 可检查双包字节码和 1920×1080 Metal 回读。

### 运行时实例

**Game 窗口**按 Ctrl+左键选择网格，Ctrl+右键轮选重叠控件。也可以直接点 Hierarchy 带绿色标记的行。运行时行显示 `@句柄`，例如 `@9` 和场景里的 `9` 是两个对象。可以按名称、类型、句柄或挂载组件名搜索。Inspector 只读显示局部变换、显示位置、控件尺寸、文字、组件开关和数值属性。对象销毁后清除其选择，重新生成的同名对象会获得新句柄。停止 Play 会清除临时对象。

**在玩法中接入**。在 `gameplay.wang` 中添加 `import "GameObject.wang" as go;`，给现有 `Session` 加入 `objects:go.World;`，在 `start` 的构造表达式中加入 `objects:go.New()`。每个 Session 保留同一个 World。Play 会在临时编译目录中提供引擎的 GameObject 和 Component 模块，已有的项目副本优先。旧工程没有这个字段时，原有角色槽仍可用。单独编译项目时需要让这两份模块也能从玩法源码解析。

在生成道具时调用一次以下代码。保留返回句柄，后续用 `Alive`、`Get`、`Destroy` 查询、修改或销毁实例。父句柄 `0` 表示根层级。

```wang
const world=session.objects;
const pickup=world.Spawn("Pickup","cube",0);
world.Get(pickup).Position(0.0,0.0,1.0);
const hud=world.Spawn("HUD","RectTransform",0);
const button=world.Spawn("Collect","Button",hud);
world.Get(button).Rect(240,72);
world.Get(button).Label("Collect");
```

3D 支持 `empty`、`cube`、`plane` 和 `pyramid`。UI 支持 `RectTransform`、`Text`、`Image`、`RawImage`、`Button`、`RectMask2D` 和 `VirtualList`。自定义组件实现引擎的 `Component` 接口，`Entity()` 返回所属实例句柄，调用 `world.Attach(c)` 挂载，`world.Detach(button,"Charge")` 卸载。检查器通过 `Enabled`、`PropCount`、`PropName`、`PropF64` 读取，不调用组件的 Tick。示例见 [Play 窗口测试](../tests/RuntimeFixture.wang.in)。

**空物体（3D Scene）**：停止播放，在 Hierarchy 选择对象。创建后直接输入名称，Enter 确认，Esc 只取消改名，不会删除刚创建的对象。撤销创建用 Ctrl+Z。

| 操作 | 结果 |
| --- | --- |
| Ctrl+Shift+N / Create Empty | 在世界原点创建空根节点 |
| 右键行 → Create Empty Child | 在当前对象的局部原点追加子节点，继承相同的角色槽 |
| Ctrl+Shift+G / Create Empty Parent | 把选中的同级分支放到新空父级下。以活动分支的原点为轴心，组内物体的世界姿态不变 |

父子同时选中只编组一次。若顶层所选分支跨父级、跨角色槽、带自转或组合变换超限，命令会拒绝，原场景不变。选中空父级会描边可见的子网格，Inspector 只编辑父级；按 Q 时橙色十字标示原点，不会挡住鼠标拾取。空节点和包含它的混合选区没有材质编辑框。

`mesh:"empty"` 不写材质或网格索引，不占三角形预算，也不会单独创建角色槽。纯空物体场景可以编辑保存，但目前至少要有一个真实网格才能构建或发布。执行 `pwsh -NoProfile -File tests/empty_ui.ps1 -Players` 可验证编组、显隐、GPU 拾取、重开与四份包内场景；不自动安装。

**父子关系（3D Scene）**：停止播放、清空层级搜索，单选一个对象，按住名称拖动。注意松开时的蓝色提示：

| 目标 | 操作 |
| --- | --- |
| 另一行正中，蓝框 | 将所拖对象连同全部后代移到目标的最后一个子级 |
| 场景标题行，蓝框 | 脱离父级，整棵子树移到最后一个根位置 |
| 同级对象之间，蓝线 | 同级排序，不换父级 |

换父级会反算局部坐标，保持世界位置、Y 轴旋转和缩放。Inspector 的 **Local / Parent #** 表示当前字段相对父级；场景手柄、网格吸附、GPU 拾取和打包使用世界变换。手柄或网格操作同时选中父与子时，沿每条链只移动最上层选中对象。角色槽位预览偏移不写回文件。点行首小三角展开或折叠，← 折叠或选父级，→ 展开或选第一个子级。搜索时平铺匹配项。Ctrl+Z / Ctrl+Y 可撤销、重做，Ctrl+S 后才写入源文件。

`assets/main.scene` 中可选的整数 `parent` 指向父级 ID，0 也是有效 ID；省略或 null 为根。父在前，后代必须连续，最多 32 条边。父级 X/Z 缩放须相等，双方 actor 相同且没有 spin（可渲染对象 ID 1 默认自转，空物体除外）。不能形成环、产生剪切或超出变换范围；无效换父不会降级成排序。构建时烘焙进 BE2，不代表运行时可以动态挂接。需要配套支持此字段的 BlackEngine 工具。

运行 `pwsh -NoProfile -File tests/parent_ui.ps1 -Players` 验证原生窗口、保存重开，并对照手写世界坐标的参考场景核验四端打包。此命令不安装产物。

**同级排序**：停止播放，切到 Scene，展开 Hierarchy 并清空搜索。从行的名称或图标按住左键，移过 4 像素后拖到蓝线再松开。多选时从组内任意一行起拖，按原列表顺序一起移动，不改变活动对象；没有拖动的单击会改为单选。停在可见列表上下边缘可自动滚动。Esc、失去捕获或在列表以外松开都不会改写文档。左侧显隐和锁定栏不启动排序。

- 层级焦点下 Ctrl+↑ / Ctrl+↓ 每次跨一个同级子树，不跨过首尾。右键置顶或置底仅在共同父级下生效。父级被选中时后代自动随行，折叠也不例外；不接受跨父级混排。参考 [Unity 7 层级操作](https://docs.unity.com/en-us/engine/7000.0/manual/unity-editor/editor-windows-views-reference/hierarchy-window/hierarchy)。
- 同级排序只改顺序，不改 ID 或变换。多个节点共享槽位时，列表中的第一个可见渲染节点决定槽位标注。2D 图集模式下层级是工具节点，编辑它不会增删精灵。

**复制和移动整棵子树**：选中父级时，即使后代被折叠或搜索隐藏，也会一起处理。父子同时入选时只处理一次。多选目标以活动对象为准。Ctrl+C 保存当时的节点和世界变换，之后改名、移动或删除原件不会改变快照。快照仅在当前编辑器会话有效，不复制外部 GLB 文件，不读系统文本剪贴板。

| 操作 | 结果 |
| --- | --- |
| Ctrl+D | 在每个原分支后创建同级副本，保留局部变换并选中新分支的根 |
| Ctrl+C → Ctrl+V | 在活动目标的整棵子树后插入同级副本，保留世界变换；取消选择后粘到根级末尾 |
| Ctrl+X → Ctrl+V | 将琥珀色虚线标记的分支移到同级目标之后，不换父级 |
| Ctrl+C 或 Ctrl+X → Ctrl+Shift+V | 粘贴为子项（局部变换）。局部值不变，新父级会影响物体在场景中的位置、朝向和大小 |
| Ctrl+C 或 Ctrl+X → 右键目标 → Paste as Child (World) | 粘贴为子项（世界变换）。按新父级反算局部值，物体在场景中的姿态不变 |
| Delete | 连同后代删除；拒绝删空场景 |

例如，角色的手上已有一个挂件：要把副本以相同的局部偏移放到另一只手，选 **Local**；要把挂件留在原地、仅改变谁带它移动，剪切后选 **World**。快捷键和两种粘贴模式参考 [Unity Hierarchy 操作](https://docs.unity.com/en-us/engine/6000.7/manual/unity-editor/editor-windows-views-reference/hierarchy-window/hierarchy)。在本编辑器的右键菜单与 Edit 里，两个选项直接列出，可搜索。

所有副本分配新 ID、更新内部分支引用，根名称按同级去重，后代保留原名。剪切保留 ID，成功粘贴前不删除；Esc、另一份复制或场景变更会取消待移动。禁止将分支剪切至自身或后代，不合规的父级不会触发普通粘贴。每次结构变更只需一次 Ctrl+Z / Ctrl+Y，Ctrl+S 才写盘。文本字段优先接收文本命令。

运行 `pwsh -NoProfile -File tests/branch_ui.ps1 -Players` 检查原生快捷键、菜单、撤销、GPU 拾取和四端场景。

验证命令（串行运行，不操作用户工程）：

```powershell
pwsh -NoProfile -File tests/row_edit_ui.ps1 -Players
pwsh -NoProfile -File tests/row_edit_ui.ps1 -Sprites
```

第一条验证 3D 原生窗口、插入线读回、菜单首尾、键盘操作、选择历史及保存重开，并从 Windows PE、Android APK、Web 构建与 iOS 源码 ZIP 核对 BE2。第二条只测 2D 编辑器，比较图集磁盘摘要及六帧 GPU 区域。两条都不安装软件。

**行内改名**：选中单个节点后按 F2，或右键 → Rename。名称在原行全选，直接输入中文或英文即可替换。Enter 或 Tab 应用，Esc 放弃，Ctrl+S 应用并保存。空名或超过 80 个字符时保留输入，避免误改下一行。改名后不再匹配当前搜索时，自动解除筛选显示该行。直接点 Inspector 名称框仍在右栏编辑。多选时不会把 F2 当作批量改名。

**创建**：左上角 + 和 Scene 模式下层级空白处右键都只显示创建菜单。输入关键词筛选，方向键选择，Enter 创建空物体、立方体、平面或棱锥。每次在原点创建静态节点，使用新 ID，自动选中。右键点击选中组之外的行，后续命令只针对该行；右键组内行不改变主对象。创建、复制、删除都可以 Ctrl+Z 一步撤销。只有显式保存才改动磁盘。

用 `pwsh -NoProfile -File tests/hierarchy_context.ps1` 在一次性工程执行定向 HWND 输入，检查名称格像素变化、磁盘改动、撤销与重做、第二个进程重开和非场景文件摘要。窗口截图来自编辑器 WGL，不是 Player，也不是人工鼠标测试。

追加 `-Players` 时，另建可玩的 3D 模板，走真实窗口新增三种图元并给棱锥输入中英文名，Ctrl+S 后以工程模式并行导出 Windows D3D12、Android APK、Web 与 iOS 源码包。需要四条构建工具链，使用本地开发签名，不发布。读取四份产物的 BE2，与已保存 main.scene 的独立烘焙结果逐份比对。Cube、Plane、Pyramid 共增加 20 个三角形，要求包中网格比编辑前增加 2640 字节。证据在脚本输出目录的 game-saved.png 和 players.json。该参数不安装应用，也不证明 iOS 真机可用。

本机验收：21,678 → 21,698 三角形，四份 BE2 的 SHA-256 均为 `7926FB865FF6EC8A93EDC80FCBA92295783D765DE343829E0078F5853EE4924B`。另对同轮 Island 做 Windows 游戏 MSI 实装、MuMu Android 15 x86_64 APK 实装和 Edge 硬件 WebGPU 验证，移动、拾取和重置通过，测试安装已移除。三件物体原点重叠，截图不能证明每件外观均正确。Editor 本身只复建并校验 MSI，不替换正在运行的用户实例。

### 多选与批量编辑

例如，要同时调整三个道具的高度：在 Hierarchy 用 Ctrl 逐个点选，或者搜索名称、点一条结果后按 Ctrl+A。到 Inspector 输入 Position Y，按 Enter。X、Z 和未选中的对象不变，Ctrl+Z 一次还原整组。**Ctrl+S 才写入场景文件**。

- **选择**：普通点击替换选择；Ctrl 点选增减成员。Scene 用 Shift 点选追加；点到已选成员只将它设为活动对象。Hierarchy 用 Shift 点选或 Shift+方向键延伸范围，Ctrl+Shift 点选追加范围。范围只取当前筛选结果，不含中间被过滤的行。Edit → Select All Hierarchy Results 与场景或层级焦点下的 Ctrl+A 都以过滤结果为准。文本框中 Ctrl+A 不会全选对象。
- **当前对象**：层级中的橙色竖线指向当前成员；右击已选成员保留整组。Inspector 标明数量和当前 ID。Scene 的可见成员画橙色外沿。行内眼睛和手形只控制该行；H、Shift+H 或右键菜单里的拾取开关作用于整组。有成员已隐藏时按 H 先全部显示，否则全部隐藏。
- **Inspector**：同值正常显示，不同值用 `—` 表示。只看不改，Tab 或 Enter 离开不会写入占位符或补写默认值。更改名称、颜色、槽位、旋转或单个位置/缩放轴时，整组采用输入值。输入无效时保留草稿，不改单个成员。
- **W / E / R**：拖动当前成员的手柄，整组跟随相同位移、相同 Y 轴转角或相同比例的缩放。旋转和缩放以各成员自身为原点，不是围绕共同中心。预览从按下时的值计算，Esc 取消；放开只产生一步撤销。当前对象隐藏时无手柄。其他隐藏成员仍属于选择集。F 仍聚焦当前对象。
- **结构操作**：Ctrl+D 和 Delete 对最高选中分支及其后代生效，禁止删空。撤销或重做同时恢复对应选择。选择和显隐本身不占场景撤销历史。角色槽位不代表父子关系。

### 框选与穿透拾取

- 按 W、E 或 R，在 Scene 空白处按住左键拖动。任一方向达到 4 像素出现选框，反向拖动同样有效。拖出视口的部分按视口边界裁切。Q 左拖仍是平移；在变换手柄上按下则操作手柄。
- 松开时只选中框内有实际可见、可拾取像素的对象。默认替换，Shift 追加，Ctrl 切换，Ctrl+Shift 移除。框选与变换以松开位置为准；Esc、失去捕获、窗口失焦或尺寸改变可取消拖动。
- 需要选被挡住的物体时，按 Ctrl+右键打开从近到远排列的列表。搜索名称、编号、类型或槽位，用方向键和 Enter 选中，Esc 退出。Ctrl+Shift+右键保留原选择。也可以在同一位置反复单击左键轮选，避开变换手柄。隐藏或禁拾的对象不参与。
- 框选和切换活动对象不修改工程文件，也不会消耗撤销记录。以上行为适用于正交、透视 Scene，不改变 Game 输入。

### 显隐与拾取

在 3D Scene 编辑时，想选中被遮挡的物体，可以单击前景物体左侧的**手形**：前景保持可见，Scene 单击会穿过它。仍可从 Hierarchy 选中前景来编辑。**眼睛**控制是否显示；隐藏时不画该物体、标签或变换手柄，也不响应 Scene 点击。点列头影响整场景，不限于搜索结果：只要还有关闭项就全部开启，否则全部关闭。

| 操作 | 效果 |
|---|---|
| H | 切换所选对象及后代显隐；输入文字时不会触发 |
| Shift+H / Isolate | 只显示当前选择及全部后代，即使之前已隐藏。再按一次退出，恢复进入前的显隐和暂显状态 |
| 眼睛、手形 | 作用于当前行整棵子树，折叠和搜索不影响范围。按住 Alt 点击仅切换该行 |
| Visibility / Revealed | 临时显示全部，再次点击还原；修改眼睛时结束暂显 |

隔离中的显隐更改是临时的，拾取开关独立保留。视图命令不提交 Inspector 草稿，不进入场景撤销栈，也不写入工程或改变 Game / Player。持久设置保存在当前用户的 `%LOCALAPPDATA%\BlackEngine\Editor\visibility`，按工程与场景区分，使用稳定节点 ID。保存场景时清理已删除对象的标记。缓存损坏时默认全部可见、可拾取，写失败时只在本次会话生效。

显隐与拾取支持层级单选和多选；不做拖刷。2D gameplay 的图集画面不使用这些开关。操作参考 [Unity 7 显隐](https://docs.unity.com/en-us/engine/7000.0/manual/working-with-scenes/scenes-manage-gameobjects/scene-visibility/controls)、[隔离](https://docs.unity.com/en-us/engine/7000.0/manual/working-with-scenes/scenes-manage-gameobjects/scene-visibility/isolation)和[拾取](https://docs.unity.com/en-us/engine/7000.0/manual/working-with-scenes/scenes-manage-gameobjects/scene-picking)。

Hierarchy 默认按可用宽度显示名称、稳定 ID、几何类型和角色槽位。点右上角的 ⋮ 可以切换到只显示名称。GLB 后面的数字是网格索引，角色列的短横线表示未绑定角色。同一角色槽位可以包含多个部件，不代表玩家或敌人等业务身份。可搜名称、`#4`、`静态`、`角色 1`、`GLB mesh 7` 或网格路径。重名时可拉宽左栏查看 ID。Scene 中的槽位标签只表示编辑布局，2D 工程的工具节点不参与游戏绘制。

## Game 工具栏

单开时，第一行保留页签及项目声明的 `game` 工具；第二行依次放画幅、缩放、播放焦点和当前模式的操作。宽度足够时，左端「显示 1 / Display 1」只标识当前预览，不提供多显示器切换。窗口收窄时省略该标识并缩短标题。自由比例和正方形不显示旋转按钮。

3D 静态预览的相机、分槽与辅助线放在 Gizmos 右侧下拉菜单。单人播放时用顶部播放按钮停止；右侧保留音频、键盘、统计，Gizmos 不向玩家注入标记。双开仍有各自的画幅、缩放和席位控制。

In single Game view, use the row under the tab for aspect, scale and play focus. Display 1 is a label. The Gizmos dropdown contains the stopped camera and guide commands; use the main transport to stop solo Play.

以下控件用于带 gameplay 的工程和 Windows 嵌入预览。未播放时的 Game 不是玩家实时画面。**Gizmos** 控制静态预览中的槽位标记，不会把 Scene 网格、手柄或业务脚本的调试图标注入原生玩家。

**开始播放时显示哪个视图**：在 Game 选择 **Play Focused**（切到游戏）、**Play Maximized**（临时放大 Game，停止时退出本次自动放大）或 **Play Unfocused**（保留当前视图）。这个选择决定编辑器视图，不是全局键盘捕获。需要将按键交给玩家时，点击对应席位的游戏画面。经典布局保持在 Scene 时，需切回 Game 才能看到玩家。

| 控件 | 作用与限制 |
| --- | --- |
| Scale / 缩放 | 100% 是按当前画幅适应可用区域。停止播放时的静态预览支持 25%–400%，在画面上滚轮按指针缩放，放大后按中键拖动平移，Esc 取消拖动。选 Fit 复位。进入 Play 时超过 Fit 的比例恢复到 100%，实际玩家保持在 25%–100%。这是预览比例，不改变渲染分辨率。 |
| 扬声器 | 仅静音对应席位。当前声音继续计时，新声音也静音；恢复时不重播已结束的音频。不改系统音量。游戏失焦仍按原有规则释放音频。 |
| 键盘 | 禁用本席游戏键盘时清除按住状态和待处理的键盘操作，保留鼠标、手柄和 Ctrl+P 系列播放快捷键。恢复后重新按键；已提交的联机输入不会撤回。 |
| Stats / 统计 | 在本席画面下方留出统计区，显示玩家客户区大小、近一秒成功呈现的帧数和本次嵌入累计帧数。打开统计区会缩小可用画面。 |

音频、键盘和统计由每个嵌入玩家独立提供。新玩家默认开启键盘、未静音。若提示玩家未确认或统计不可用，请检查引擎版本并重新构建，不要把缺失数据当作 0 FPS。统计打开且子窗可见时约每 500 ms 读取一次，首秒不外推。暂停模拟后画面仍可刷新，所以 **FPS 不等于游戏 tick、显示器刷新率或 GPU 耗时**。

## Game 独立画幅

默认工作区只有一个 Scene 和一个 Game。按 **Ctrl+P** 播放可信工程。Game 标签下方的 **Free Aspect** 可以选择预设，或输入宽高比，例如 2340x1080。在 Scene 里换镜头不会重启游戏。退出播放仍保留画幅。

需要同时对比横竖屏时，保存工程后按 **F6** 确认双开。这时才显示 P1 / P2：

1. P1 选 **16:9**。P2 选 **9:16** 或搜索工程设备表里的机型，例如 `iPhone`。列表取自打开工程时的 `assets/devices.json`；设备默认采用表内方向。上下键、翻页、滚轮或鼠标选行，Enter 应用、Esc 取消。选择期间原生子窗口暂时隐藏，菜单不会被玩家挡住。
2. 也可以输入 `2340x1080` 或 `2340×1080` 后选自定义行。宽高都须为 1–16384 的整数，长短边比不超过 8。**Project / 工程** 取打开列表时有效的工程宽高，不跟踪后续改动。
3. 比例右侧的横竖屏图标交换该席宽高。自由比例和正方形无需旋转。两个横屏挤在一起时，点 **Stack / 上下**（P1 上，P2 下），点 **Side / 并排** 恢复左右排列。Shift+Space 可以放大整个 Game 区域。
4. 选择 **Free Aspect / 自由比例** 解除宽高比约束。若想填满可用区域，再把 Scale 设为 100%。每席画幅、缩放与双开排列方式只在当前编辑器会话保留；停止再播放不会重置选择。单开用 Stop 停止本局。双开时按 P1 / P2 可分别停止或重启，联机双开则结束整组。

这是**可用窗口内的等比预览**，不是指定尺寸的离屏渲染。比如选 1920×1080，实际客户区可能只有 640×360。WGL / D3D12 玩家直接接收新的客户区尺寸，并按游戏自身逻辑重新绘制；编辑器没有拉伸截图。不会模拟 DPI、刘海、安全区、系统性能或实际触控设备。若要修改导出分辨率，仍需编辑游戏设置并保存。切换画幅不发送暂停或单步命令；需要同一帧比较时先暂停，联机模式须等两席确认相同 tick。

## 嵌入播放

3D 单人 Play 由[编辑器视口](#对象快捷键)直接绘制。下列原生窗口与热重载流程仅适用于支持 Windows 嵌入播放的玩家版本。

在可信 gameplay 工程中保存设置和场景，点 ▶ 或按 **Ctrl+P**。首次播放点右下角 **信任并播放**，Esc 取消；授权仅保留到本次关闭工程。单人 Play 自动监听已保存的兼容 Wang 玩法和图中的资源，停止后结束监听。工具栏及空闲预览不显示热更开关。Console 可查看发布、编译及失败信息。F5 独立运行、F6 双开和发行构建不启动此监听。

1. **构建**：Game 中显示当前阶段和已用秒数，蓝色段表示步骤而非百分比。点 Console 查看构建输出；点 Stop 取消。
2. **校验**：核对本次构建的程序和玩家配置。失败时看 Console，先检查项目身份和构建错误。
3. **启动**：确认是本次启动的原生玩家窗口，并等待其响应播放控制，再嵌入 Game。单人 Play 最多等待 210 秒获取本次构建的玩家进程；验证成功后另给 30 秒等待窗口就绪。

2 by 3 同时显示两个视图，点击 Scene 不会隐藏下方的玩家。经典布局切到 Scene、单独放大 Scene，或打开画幅等选择菜单时，原生子窗暂时隐藏。暂停、继续和单步作用于原生玩家，不播放截图。若游戏已就绪但仍无画面，先关闭菜单并切到 Game；仍无画面时可在可信项目按 Ctrl+P 停止，再用 F5 对照独立玩家，并记录 Console 中的错误。

## 3D 材质

**移除和添加**：停止播放后，点 Material 标题行的 **Remove**，或在 **⋮** 里选择 **Remove Component**。折叠状态也能移除。网格、层级和资源文件保留；移除的是基础色、贴图层、染色和自转。**Ctrl+Z** 恢复原材质，**Ctrl+Y** 重做。**+ Add Material** 添加白色无贴图的新材质，不找回旧值。多选时一次撤销；混合选区只给缺失的网格添加。含空物体、只读色值或文档冲突时不能执行。

按 **Ctrl+S** 保存。场景中的 `"material":false` 由新版 BlackEngine 的 `tools/read-scene.ps1` 解析，旧引擎不识别；请配套更新。停止播放时 Game 的 Stats 叠层显示预览尺寸、三角形等数据，不报告虚构帧率。

在 Demo3D 停止播放，在 Hierarchy 选一个或多个网格对象，展开 **Inspector → Material**。选区包含空物体时不显示材质。不同值显示短横线，编辑只修改该项，整组选区一次撤销。按 **Ctrl+S** 保存场景。

| 控件 | 操作 |
|---|---|
| Color / 基础色 | 输入六位 RGB。右键复制、粘贴、重置只改颜色，不动材质绑定。 |
| Texture / 贴图层 | 选择 **0 · Off** 停用贴图，或输入文件名、编号筛选。↑ ↓、Page Up / Down、Enter、Esc 均可用。 |
| Tint / 共享配色 | 开启时，预览和烘焙使用主资源组颜色，保留对象自己的 RGB。关闭后重新使用对象颜色。 |
| Spin / 自转 | 控制玩家中的自转。引擎不允许父子链中的节点自转，这些对象的开关不可用。 |
| Texture preview / 贴图预览 | 查看原始尺寸和文件路径。1×、2×、4× 仅预览贴图重复，便于检查接缝，不改变 UV、场景或导入设置。查看实际平铺效果请看 Scene 或 Game。 |

**查看网格上的效果**：改动会直接显示在 Scene 和停止播放的 Game，无需先保存。两者都按主资源组配色、平行光和环境光着色。按网格法线的主轴选择投影面，纹理相对物体原点重复，透明部分保留基础色。选中时只有 Scene 增加橙色轮廓。临时关闭 **Scene → Gizmos → Scene materials**（场景 → 辅助 → 场景材质）可对照原来的基础色视图；不影响 Game、构建或场景历史。自转、实际角色位置、后处理和运行时换包请按 Ctrl+P 查看。

磁盘上的图、层表和贴图被替换时，编辑器在下一次文件检查后重新载入。拖动期间会延后。若有层解码失败，整组撤下，视口底部显示原因；修复资源后会自动恢复。原地重写且保留文件标识、长度和修改时间时，修改可能无法检测；先保存场景，再点 Reload。预览不执行工程脚本。

**从 Project 赋值**：先在 Inspector 展开材质并查看贴图层，再单击 Project 中的贴图。若该文件在主资源组内只对应一层，底栏会出现 **Assign layer**。点击或按 **Ctrl+Enter** 才会赋给之前选中的对象。文件未绑定、重复绑定或映射刚被修改时，不自动猜测层号；重新打开下拉列表确认。未绑定文件需要先修改工程的资源图或层表，本操作不导入文件。选择脚本或 Spine 文件仍使用各自的快捷键。

列表读取 `assets/game.graph.json` 的 `main` 包及其依赖，解析单图或连续编号的 `be.layers/1`（2–64 层）。层号和资源组之间的关系见[引擎文档](../../BlackEngine/docs/material-layers.md)。节点 #1 的省略值为第 1 层、启用共享配色和自转；其余节点默认关闭三项。重复选当前值不补写省略字段。

**读取限制**：图、层表及调色板单份 ≤256 KiB，共享 1 MiB 文本预算，只解析受限的字面 JSON；不允许越级、链接和嵌套层表。PNG 清单检查文件头及尺寸，不代替完整导入。贴图需同尺寸，每边 ≤2048、总像素 ≤4194304。Inspector 缩略图与双视口预览另受解码限制（PNG ≤16 MiB、调色板 JSON ≤64 KiB）。本机 Windows 需兼容 GLSL 1.20，着色器不可用时显示提示和原来的基础色视图。失败时仍可 Off，不会生成虚假贴图。只更改现有渲染器属性，不提供自定义 Shader 或 PBR 参数。

**复验**：执行 `pwsh -NoProfile -File tests/material_ui.ps1 -Players`，检查输出目录的 1920×1080 原图、`changed-pixels.json` 和 `players.json`。若 Edge 有硬件 WebGPU 且 Node 能解析 playwright-core，再运行 `node tests/component_web.mjs <本次输出目录> --material`。两帧分别按实际旋转角度反投影、计算材质采样并与 GPU 读回对比。导出不表示已在各设备运行。

## Inspector 组件操作

蓝色标题对应变换，紫色对应材质，青绿色对应项目 Wang 检查器。材质标题上的红色「移除」按钮位于六点拖拽抓手左侧。移除后可按 Ctrl+Z 恢复。标题之间有独立分隔线。单击折叠或展开该组。未搜索时按住 Alt 点击内置组件标题，还会同步折叠或展开 Wang 表单。点击 **Wang Inspector ↗** 可在 code 中打开项目扩展。单选网格对象时可查看对象 ID、三角形数与网格批次数。

在 **组件 → Wang 组件 API** 中查看脚本接口、复制示例，或在 code 中搜索 `Component`。详见[组件挂载](../../docs/components.md)。

在 Scene 选中物体，点 **Transform** 或 **Material** 右侧的 **⋮**，也可右击标题。左键点标题仍只折叠或展开。菜单可直接输入中英文搜索，用方向键、Enter 和 Esc 操作。

- **复制局部变换**：在源物体选 **Copy Component**，再选一个或多个目标，点 **Paste Component Values**。例如复制位置 `[0,1,0]` 到 Y 缩放为 2 的父物体下，子物体相对父级向上 2 个世界单位（父级未旋转、无其他缩放时）。不会复制父级、Actor、模型、名称或启用状态。
- **三轴旋转**。Transform 里的 X、Y、Z 使用局部角度，分别对应场景文件的 `pitch`、`yaw`、`roll`，文件单位为弧度。缺失的角度按 0 处理。物体先沿局部轴缩放，再按 X、Y、Z 的顺序旋转。已有的 Y 轴旋转环仍可使用。为了避免剪切变形，子物体有 X 或 Z 旋转时，父级的世界缩放需要三轴相等。
- **同步缩放**。缩放标签旁的锁默认打开。点击使锁变蓝后，输入任一轴的值或左右拖动任一轴的字母，X、Y、Z 都采用同一个值。例如原来是 `[1,2,3]`，在 X 重新输入 `1` 并按 Enter，就会得到 `[1,1,1]`。只点锁或按 Tab 不改变现有数值。再点一次即可分轴编辑。锁只作用于本次编辑器会话的 Inspector，不写入场景。
- **拖动数值**。左右拖动轴字母预览缩放和旋转，Shift 精调、Ctrl 加速，松开提交一次，Esc、右键或失去捕获时取消。多选时输入值会应用到全部所选物体。锁定后也能从当前活动物体的缩放开始拖动。

**只改一项**。右击位置、旋转、缩放的标签或输入框。输入框有焦点时也可以按 **Shift+F10** 或键盘菜单键。先校验当前输入，无效时保留草稿。X/Y/Z 菜单作用于整组三轴。完整变换可以只粘其中一项，单项不能反向覆盖整组。重置位置与旋转为 0，缩放为 1。
- **基础色**：在材质标题或颜色行复制、粘贴或重置为白色。只改 `rgb`，不替换贴图或清除 `tint`；资产组仍可在烘焙时覆盖颜色。选择包含空物体时不显示材质。2D gameplay 的工具节点不控制运行时精灵。
- **多选**从当前活动对象复制，菜单显示源 ID；粘贴或重置作用于所有选中对象，包括同时选中的父子。全部合法才一起应用，Ctrl+Z 一步撤销，Ctrl+Y 重做。值相同不增加历史。组件剪贴板只在本次工作区有效，与层级对象和系统文本剪贴板分开。
- **Ctrl+S** 才保存。外部场景变化时旧菜单失效；如遇冲突，先保留本地草稿再决定是否重载。

## Inspector 搜索

在 Scene 选中 GameObject，点击对象名下方的搜索框或按 **Ctrl+Shift+F**。编辑 Inspector 字段时也可以按 **Ctrl+F**。Hierarchy、Project 和 Console 的局部搜索仍按各自焦点处理。

- 中英文均可搜，不区分英文大小写。输入 `Transform` 查看整组，`Transform 缩放` 只显示缩放行，`颜色` 定位材质 RGB。对象名始终可见。匹配的分组会自动展开，清空后恢复之前的折叠状态。
- 在搜索框按 Enter 或 Tab 编辑首个匹配字段，Shift+Tab 从末项开始。编辑时 Tab / Shift+Tab 只在匹配且展开的字段中循环。
- 点 **×** 清空并继续输入，搜索框内按 **Esc** 清空并退出搜索。筛选本身不修改场景，不占用撤销记录。

## 项目 Wang 扩展与热重载

1. 在工具菜单或主窗口顶部打开 **Wang 扩展**，点 **创建注解扩展示例**。新建的 [Extensions.wang](../examples/hot-extensions/Extensions.wang) 和 [EditorApi.wang](../examples/hot-extensions/EditorApi.wang) 都在项目的 `Editor/` 目录。创建或打开工程不会执行脚本。
2. 点 **在 code 中编辑**，审查入口和导入模块。只对可信工程选择 **信任并启用热重载**。授权只在当前会话生效。保存源码、切换选中对象和点击按钮都可能以本机用户权限执行代码。
3. 在 code 或外部 IDE 中保存即可更新。**重新加载** 会立即发起检查。**停用扩展** 会卸载本次注册并保留设置值，未完成的旧回调结果将被丢弃。

### 直接在方法上标注按钮

下面是一个完整的 `Editor/Extensions.wang`。保留同目录 SDK，在数字框改值，观察摘要，再点 **恢复**。关闭 **启用** 会隐藏数字框并禁用按钮。

```wang
import "EditorApi.wang" as ui;

@Editor.Inspector("health", "Health", "生命值")
class Health {
    @Editor.Label("Enabled", "启用") @Editor.Default(true)
    enabled:bool;

    @Editor.Label("HP", "点数") @Editor.Range(0, 100) @Editor.Default(100)
    @Editor.ShowIf(nameof(Health.enabled))
    @Editor.OnValueChanged(Health.Update)
    hp:int32;

    @Editor.Label("Summary", "摘要") @Editor.ReadOnly
    summary:string;

    fn Update(){self.summary=ToString(self.hp)+"/100";}
    fn CanReset()->bool{return self.enabled;}

    @Editor.Button("Restore", "恢复", id="restore")
    @Editor.EnableIf(Health.CanReset)
    fn Reset(){self.hp=100;self.Update();}
}

@Editor.Toolbar("Slow", "慢放", zone="play-after")
fn Slow(){ui.TimeScale("0.5");}
```

按钮也可用 `@Editor.Button("恢复",onClick=Health.Reset)` 指向类中的另一个方法。条件方法无参数且返回 bool。按钮和修改回调可无参或接收一个 `ui.Request`。每个请求用当前字段快照构造实例，只提交改动的字段。编译器检查方法签名、可见性和引用。声明顺序、标题或行号变化都不改变自动分配的命令 ID。重命名后仍需保留绑定时，显式填写以小写字母开头的 `id`，最多 32 个小写字母、数字或下划线。

### 用注解生成控件

| 注解 | 行为 |
|---|---|
| `@Editor.Inspector`、`@Editor.ProjectSettings` | 每个类选一种。参数依次为稳定 ID、英文名和中文名。缺省使用类名。单选物体后编辑对象属性，Ctrl+, 中编辑项目设置。 |
| `@Editor.Label("Gain","增益")`、`@Editor.Tooltip("说明")`、`@Editor.Group("音频")` | 设置字段标签、提示和分组。检查器支持按中英文名、分组和字段名搜索。 |
| `@Editor.Default(value)`、`@Editor.Order(-1)` | 覆盖默认值，或改变顺序。顺序值相同时保持源码顺序。 |
| `@Editor.Range(0,2)`、`@Editor.Step(0.05)`、`@Editor.Min(0)`、`@Editor.Max(50)` | 数值上下界与步进。`Range` 生成可拖动滑杆和输入框。浮点数最多六位小数。 |
| `@Editor.Dropdown("A\|B\|C")`、`@Editor.Required`、`@Editor.ReadOnly` | 字符串选择、必填文本、只读。选项在 Wang 字符串里用竖线分隔。 |
| `@Editor.ShowIf(nameof(Wave.enabled))`、`@Editor.EnableIf(nameof(Wave.enabled),false)` | 使用同一表单的字段控制显示或启用。省略第二个参数时与 true 比较。拒绝不存在的引用和循环依赖。 |
| `@Editor.HideInInspector` | 忽略该字段。可用于隐藏容器等不支持自动绘制的类型。 |
| `@Editor.FormerlySerializedAs("gain")` | 将旧名写在新字段上，读取兼容旧值。新键已有值时优先保留，下一次确认修改或保存时迁移。 |
| `@Editor.Toolbar`、`@Editor.Button`、`@Editor.Preview` | 标在函数上。分别注册工具栏按钮、Inspector 按钮、指定文件后缀的绘制回调。Wang 根据事件调用已检查的函数。 |

自动表单支持 `bool`、`int32`、`int64`、`float32`、`float64` 和 `string`。可用 `int` 和 `float` 表示相应的 64 位类型。用 `r.Property("wave",nameof(Wave.gain))` 和 `r.Option("review",nameof(Review.rate))` 读取值。名称和静态类型查询在编译时完成。报错后可在扩展窗口点 **在 code 中定位**。

### 迁移已有工程

- 先保存自己的扩展文件。停用后点 **安装或更新 SDK**。仅缺失的 SDK 和内容与出厂版本完全匹配的旧 SDK 会被写入。保留自行修改的文件，按新 SDK 的 `@Editor.Host` 入口手动合并。
- 项目入口直接导入一个带 `@Editor.Host` 的 SDK。去掉原先的手写 `main`、`Draw`、`Bind` 和单独的注册程序。给扩展注解加上 `Editor.` 前缀，给回调传声明引用。完成引用迁移后即可移除旧辅助文件。多文件扩展在入口中直接导入需要注册的模块，并公开相应的类和回调。
- 使用支持 `--editor-entry` 的 Wang Release。编辑器运行 `wang run --editor-entry Editor/Extensions.wang` 并传递当次请求。检查语法与类型可用 `wang check --editor-entry Editor/Extensions.wang --ownership`。缺失 SDK、手写主函数以及重复或不合法的命令 ID 会阻止本次加载。

### 玩家构建边界

游戏打包排除整个 `Editor/` 目录。共享源码用 `@Editor.Only` 标记只在编辑器使用的类型、函数、方法和全局。启用 `--strip-editor` 时，编译器剔除工具声明、事件函数和 `@Editor.*` 元数据，保留普通字段布局。游戏逻辑仍依赖工具声明时会报告错误。

### 热重载与持久化

- 编辑器后台检查 `Editor/` 中的 Wang 脚本、子目录模块、包配置和项目根目录的 Wang 配置。内容相同的保存不增加版本，连续变化合并后等待 180 毫秒再执行。内置 code 保存会主动通知监视器，外部编辑器依赖定期扫描。
- 重载会等待输入确认、拖动释放或取消。注册内容通过全部校验后一起切换。慢回调结束时会复核源码，过期回复不会覆盖新版本。脚本已在本机执行的外部操作不会被自动撤销。
- Inspector 编辑值以场景相对路径和稳定物体 ID 为键，存入 `Editor/inspector-values.json`。回车、切换开关和释放滑杆时保存。支持当前对象的撤销、重做与字段重置。文件被外部修改时，会阻止覆盖并提供重载。此文件用于编辑器扩展，不会自动向玩家添加游戏组件。
- 项目设置保存在 `Editor/project-settings.json`，需要显式保存。两种作用域均按模块 ID 与字段名匹配，重排不改变值。删除字段保留旧覆盖值，恢复相同字段后重新使用。切换类型时单独保留不同类型的覆盖值。单个表单最多 32 个字段，每个作用域最多 24 个表单。

### 回调和数据

SDK 保留标准输出供编辑器读取。每次请求使用独立进程，无需重编或重启编辑器。

| 声明 | 可用操作 |
|---|---|
| `@Editor.Register` | 在注册时追加动态 `ui.Rule` 或 `ui.Tool`。保留静态 `toolbar.beui`、`inspector.beui`、`settings.beui` 时请避免重复 ID。 |
| `@Editor.Inspect` | 通过 `ui.Field` 展示单选对象信息。顶层 `@Editor.Button` 生成动作行。总共最多 16 行。 |
| `@Editor.Preview(".amp", "Peaks", "振幅", priority=90)` | 从 `r.target` 读取当前资源。编辑器按后缀和优先级选择绘制函数。使用 `Box`、`Line`、`Triangle`、`Circle` 和 `Label`，坐标范围为 0–1000，颜色用六位 RGB。最多 1024 条指令，标签至多 64 个，圆至多 128 个。 |
| `@Editor.Toolbar`、`@Editor.Button` | 在回调中调用 `ui.Status`、`ui.TimeScale` 或 `ui.Refresh`。 |

`r.Get("id")`、`name`、`mesh`、`position`、`scale`、`pitch`、`yaw`、`roll`、`asset`、`rate`、`language`、`suffix`、`priority` 为字符串。布尔字段 `playing`、`paused`、`active` 和数字 `actor` 可通过 `Json.Get(r.context,key)` 访问。

监视范围为 `Editor/` 下最多 1024 个源码及包配置文件，目录遍历上限 16384 项。请求上下文上限 8 KiB，标准输出上限 256 KiB，单次脚本运行约 9 秒超时。编译失败时保留上次有效界面并暂停回调。修复并保存后自动重试。

## 检查器底部预览

在 3D 场景里选择物体，检查器底部独立显示它的网格。拖动模型旋转，滚轮缩放，右键复位。点标题折叠，拖动上沿调整高度。工具从左到右依次控制自动旋转、地面、复位、重载、固定。固定后可切换选择，对照其他物体的属性。选择项目中的 GLB 显示第一份网格，双击可进入完整模型检查器。播放栏的[时间缩放](toolbar.md#播放键与时间缩放)也控制自动旋转。

在项目 `Editor/` 中添加 [previews.beui](../examples/inspector-preview/previews.beui)，可为自定义资源注册预览。用 Tab 分列，UTF-8 文件上限 32 KiB，最多 64 项。单击项目资源后可用预览栏的刷新按钮重读声明和文件。

```text
BEPREVIEW1
.tide	image	60	Tide map	潮汐图	.thumb.png
.wave	text	30	Forecast	潮汐预报	-
.packet	hex	10	Packet	数据包	-
```

每行依次是小写文件后缀、适配方式、0 至 999 的优先级、英文名、中文名、缩略图后缀或 `-`。相同后缀与优先级不可重复。优先级高者优先，同级选择更长的后缀。例中导出器只要在 `assets/Lake.tide` 旁生成 `Lake.tide.thumb.png` 就能展示自定义格式。文本与十六进制模式限 256 KiB 文件，分别展示最多 128 行与前 1024 字节。未知格式提示注册位置。项目声明只能选择数据适配方式。

需要编写自定义绘制逻辑时，优先使用[项目 Wang 扩展与热重载](#项目-wang-扩展与热重载)。启用的项目预览器优先于数据声明，停用后恢复原预览。底层宿主仍可实现 `PreviewRegistry.Renderer`，普通项目无需修改编辑器源码。

## F1 使用指引

主窗口按 **F1** 或点顶部问号。方向键和回车切换步骤，Esc 退出。设置窗口内也能启动。录制整个编辑器可把提示、聚光区域和面板操作一起录下来。独立 code 窗口中的 F1 仍查询代码文档。

项目可在 [editor-guide.beui](../examples/inspector-preview/editor-guide.beui) 增加最多 8 套双语引导，每套最多 24 步。文件以 `BEGUIDE1` 开头，用 Tab 分列。第二行起使用 `tour / 标识 / 英文名 / 中文名` 和 `step / 控件 ID / 触发方式 / 英文标题 / 中文标题 / 英文正文 / 中文正文`。重新打开 F1 即可读取。控件 ID 来自该帧注册的命中区域。折叠面板或改变布局后，找不到目标时可跳过该步。

`show` 仅提示，适合 `preview:pin`、`PlayMode`、`rate:edit` 等。 `click` 等待用户实际点击导航控件，只支持 `ProjectSettings` 和 `prefs:` 下的 Player、Identification、Editor、Icons、Modules、Overview。指引不会代点授权、播放或保存。已有的三种扩展声明均可从项目面板在 code 中打开。Tab 输入真实制表符，保存前检查文件格式。

## 项目设置与构建设置

**Ctrl+,** 从工作区或 code 打开项目设置。也可点击左上角的项目名。在玩家设置页直接输入关键词，或在设置里再按 **Ctrl+,** 聚焦全局搜索。**Ctrl+F** 在键盘和手柄页搜索按键，在其他页面搜索全部设置。中英文可混搜，空格分隔的关键词要同时命中。例如输入“分辨率 宽”后按 Enter，光标会落到宽度输入框。用 ↑ ↓ 或 Page Up / Page Down 选结果，Esc 取消搜索。已修改的键位、后处理或扩展值须先保存或放弃，跨页搜索不会丢弃草稿。

### 项目图标与扩展模块

进入 **项目图标** 后，在左侧选择替换位置，在右侧搜索项目图片并单击预览。支持 `assets/` 内的 PNG、JPG、JPEG、WebP、BMP 和 TGA。优先使用带透明边缘的方形 PNG。替换位置包括项目标志、播放控制、代码入口、视图标签、组件及项目自己添加的设置模块。点击 **恢复默认** 可移除当前覆盖。图片缺失或无法解码时显示内置图标。这里改变的是编辑器显示，发布应用的图标和应用 ID 保持原样。

**扩展模块** 可以创建示例。已有声明时，点 **在 code 中编辑** 打开 `Editor/settings.beui`。使用 UTF-8 和 Tab 分列，第一行写 `BESETTINGS1`。按 Ctrl+S 保存后，用 Ctrl+, 再次打开设置或点 **重载**。模块和字段会加入导航和搜索，无需重新编译编辑器。[完整示例](../examples/Settings/settings.beui) 包含玩法和音频两个模块。

| 行类型 | 按顺序填写的列 |
|---|---|
| 模块 | `module`、模块 ID、英文标题、中文标题 |
| 开关 | `bool`、字段 ID、英文名称、中文名称、`true` 或 `false` |
| 整数 | `int`、字段 ID、英文名称、中文名称、默认值、最小值、最大值 |
| 选项 | `choice`、字段 ID、英文名称、中文名称、默认值、用 `|` 分隔的可选值 |
| 文本 | `text`、字段 ID、英文名称、中文名称、默认值 |

ID 以英文字母开头，只用字母、数字和下划线，最多 32 个字符。`icon` 是保留模块名。每个文件最多 24 个模块，每个模块最多 32 个字段。文件上限 64 KiB。声明只生成表单，不会执行脚本。

点击 **保存设置** 或按 **Ctrl+S** 保存图标和模块草稿。首次写入需确认信任本项目。覆盖值存入 `Editor/project-settings.json` 的 `values` 对象。例如 `gameplay.lives` 是整数，`icon.Scene` 是项目相对路径。未覆盖的字段沿用声明里的默认值。项目模块需要主动读取这些值，编辑器不会自动改变游戏逻辑。外部文件变化会阻止覆盖，保留草稿。再次点击 **重载** 确认放弃草稿后才能用磁盘版本替换它。

### 内置设置

- **Ctrl+, → Keyboard**：[键盘改键](keyboard.md)。按键定位后可勾选多个动作或交换两键。R 保留用于重启。Ctrl+S 只保存键盘设置，重建玩家后生效。
- **Ctrl+, → Gamepad**：[手柄改键](gamepad.md)。2D / 3D 游戏工程可搜索按键、交换或勾选多个动作。Ctrl+S 单独保存手柄映射，重新构建玩家后生效。
- 点左上工程名，或 **Edit → Project Settings**。Player 调整标题、速度、配色、分辨率和横竖屏，可调用设备搜索。输入时 Tab 跳转、Enter 应用到草稿、Ctrl+S 显式保存；正常撤销、重做、重载确认与外部冲突保护仍有效。退出窗口不自动保存。Identification 中的应用 ID、版本、构建号只读。Editor 中的字体、语言是本机偏好，也可以重置布局。
- 点工具栏 **Build 右侧小箭头**，或 **File → Build Settings**。查看当前场景、游戏入口、Windows x64 目标、身份和输出，复制构建路径或返回场景。保存文档、解决冲突、停止任务后，按需选择 Check / Test / Verify / Build / Build and Run。**Build 主按钮和 Ctrl+B 仍直接构建**；构建、测试、验证或运行可能执行工程代码。
- **Window** 菜单和命令搜索也能进入。两个页面互通，使用编辑器内部模态窗口；Esc 先取消输入或设备选择，再关闭窗口。嵌入播放时先停止。不模拟多平台配置。

### 在当前局试改 Framework233

先在引擎仓按 `docs/project-framework.md` 将框架安装到可信项目。默认的 3D 单人 Play 需要重新启动才能载入新代码。仅需资源时使用 Tools → Asset Live。需要在单独窗口预览代码时，点 **Tools → Code Live / 工具 → 代码热更**，核对工程后确认本次授权；Esc 取消。需要匹配支持框架副本的 BlackEngine 工具链。

在项目自己的 `vendor/Framework233-BlackEngine/src/` 修改方法并保存。在 **Console** 搜索 `code-`：`code-ready` 只表示编译产物就绪，`code-accepted` 才表示玩家已接管。`code-failed` 或 `code-rejected` 时先修正源码再保存；要改字段、导入、文件集合或包版本，请先 Stop，再重新启动。别在监听期间升级框架。

编辑器仓复验：`pwsh -NoProfile -File tests/framework_code_live.ps1`；加 `-Baseline` 跑未安装框架的普通模板。每个模板使用独立测试项目，校验本次授权、同一玩家进程、Console 回执、停止与磁盘恢复。GPU 逐帧判定另见引擎 `docs/native-gameplay-reload.md`。

### Windows 玩家图形 API

在 GPU 实战项目中打开 **文件 → 平台构建设置**。Windows Player 默认选择 **Direct3D 12**（要求 feature level 12_0），也可显式选择 **OpenGL 3.3 / WGL**。蓝色按钮标记当前选择。关闭面板保留选择，重新打开工程恢复 D3D12。切换不会触发构建或改写工程文件。软件模板使用自己的播放器。编辑器的 Scene 和界面仍使用 OpenGL。

- Build、Verify、Build and Run 经可信引擎 `tools/templates.ps1` 传 `-GraphicsBackend wgl` 或 `-GraphicsBackend d3d12`。Live、代码热更在显式启动时向 `tools/live-graph.ps1` 传同一选择。Check、Test 和 Replay 不传该参数。请配合支持此参数的匹配版本引擎；缺少后端检查脚本时明确拒绝 D3D12，不自动降级。
- 嵌入单开和双开先构建一次，锁定可执行文件后用 `tools/windows/check-profiles.ps1` 核对应用 ID、文件摘要及所选后端的实际 PE 导入。校验失败不启动。P1、P2 包括重启槽位共用这份已核验程序，仍使用各自档案。
- 复验使用 `pwsh -NoProfile -File tests/settings.ps1` 检查切换、关闭重进、任务禁用和文件不变。Windows Player 恢复构建后，用 `pwsh -NoProfile -File verify-duo.ps1 -GraphicsBackend d3d12 -Sprites -CheckBuild` 检查双开。去掉 `-Sprites` 测 3D，传 `-GraphicsBackend wgl` 测兼容路径。结果保存在 `build/pair-*/`。若 PrintWindow 只返回纯色，像素检查会失败。

**窗口采样约定**：`verify-solo.ps1` 和 `verify-duo.ps1` 对嵌入 WGL 的玩家和对应父窗口统一使用 `PrintWindow(..., PW_CLIENTONLY)`；D3D12 保留 `PW_CLIENTONLY | PW_RENDERFULLCONTENT`。此机器上的 WGL 全内容重定向曾在首张只返回白色，单步时也可能读到上一张。不要在失败后挑选图片或拼接画面。单开比对暂停、单步及恢复的独立原图，双开比对每名玩家和父窗口实际位置的像素。Layout 菜单打开时，两个原生子窗口应隐藏；选择 Inspect 再切回 Classic，子窗口必须改变尺寸后恢复，PID 和 HWND 不变。工作区自身的 WGL 后缓冲截图与玩家画面分别保存。

### 本机联机双开

**Tools → Duo mode / 双开模式** 只出现在 GPU 实战工程。默认独立双开，P1、P2 各自保存、分别重启。要测试联机：

1. 选 **Tools → Start sync server / 工具 → 启动联机服务器**，等顶部 **WS :17841** 变绿。必须由本窗口手动启动；若端口正被占用，不接管已有服务。选择模式、开工程或按 F6 均不会代为启动。
2. 选 **Frame sync / 帧同步**（2D、3D）或 **State sync / 状态同步**（仅 3D）。帧同步把两席同一 tick 的按键发给双方，具体操作由工程决定。状态同步只由 P1 操作，P2 镜像角色姿态，不是复制完整世界或存档。
3. 保存后按 **F6**，核实项目可信再点 **信任并双开**。编辑器构建并核验当前所选 Windows 后端的同一可执行文件，传入两个独立玩家身份和相同的随机房间。每次开局分配新房间。确认框上按 Esc 取消。
4. 两个玩家就绪后，点顶部 **暂停** 或按 **Ctrl+Shift+P**。按钮变黄表示正在等网络确认，显示相同 tick 后才算暂停。两席会完成已经发出的输入或快照。暂停时可切回 Scene 查看，回到 Game 后仍停在原处。
5. 点 **单步** 或按 **Ctrl+Alt+P** 前进一个网络 tick。运行中直接单步会先协调暂停。连点最多排 60 步，每次必须等双方确认；不会把帧同步中 P2 已经提交的下一帧输入丢掉。再次按 **Ctrl+Shift+P** 继续播放。网络 tick 不等同于墙钟秒数或项目内部每个系统的更新次数。
6. 底栏显示姿态和可选的 VFX 摘要，窗口够宽时两席标题也显示各自的姿态摘要。如果同 tick 的摘要不一致，标题会变红，Console 留下两份数值，并取消队列中剩余单步。此时可以主动继续，不会自动跳过分歧。摘要仅覆盖角色姿态和粒子，不保证整个世界或像素相等。
7. 联机不读写独立存档。点任一席上方的 **结束双开**，或关闭一个玩家、停止服务，均结束整组。控制命令被拒、等待确认超时也会停止两席，避免重复步进；需使用配套的 Editor 和引擎重新构建。再次按 F6 需重新确认。回到 **Independent / 独立** 恢复原有双开行为。单开不受影响，模式不会写进项目。服务可从 Tools 单独停止，关闭编辑器也会回收。

**项目自定义操作**：未提供 `src/Duo.wang` 时，Windows 帧同步默认按位合并两席输入（OR），共同控制同一份模拟。若提供该文件，重新构建后由项目的 `frame(session, tick, p1, p2)` 分别解释两席输入。引擎仓的 `examples/duo/Duo.wang` 是 3D 实战示例：P1 操作角色，P2 操作第一颗宝石。请在独立工程副本试用，切换模式本身不会安装示例或修改源码。

**存档兼容性**：只有联机双开不读写存档。单开和独立双开的存档绑定构建时的工程源码摘要。新增、修改或移除 `src/Duo.wang` 等源码会改变摘要，重建后旧档可能被拒绝，即使再切回独立模式也不会自动迁移。请先备份原工程和独立存档。

仅本机 `ws://127.0.0.1:17841/sync` 开发测试，不是远程联机、掉线续局或公共服务。绿色状态表示本窗口服务就绪，不表示两席已经完成握手。看各自 `player.log` 的 `sync-ready` 与同 tick 的 `sync-frame` / `sync-state`，异常查看 `sync-failed` 和 Console。

本机复验（同一时刻仅运行一个，端口占用时脚本拒绝运行）：

```powershell
pwsh -NoProfile -File verify-network-duo.ps1 -Mode frame -Restart -Particles -LongHold
pwsh -NoProfile -File verify-network-duo.ps1 -Mode frame -Sprites
pwsh -NoProfile -File verify-network-duo.ps1 -Mode state -GraphicsBackend d3d12 -Particles
```

脚本创建一次性工程和账号，在 `build/network-*/report.json` 比对双方采样 tick、输入、相位、暂停回执与姿态摘要，另存独立玩家图和工作区图。工作区抓帧不包含原生子窗口。暂停前后对每个玩家单独做像素哈希比对；`-LongHold` 验证超过 30 秒的暂停，`-Particles` 核对特效时钟与摘要。只测菜单和服务未启动时的拦截可加 `-UIOnly`。

## 常用按键

| 操作 | Windows |
|---|---|
| Scene / Game / Inspector / Hierarchy 查找 / Project | Ctrl+1 / 2 / 3 / 4 / 5 |
| Console / 全局搜索 / 命令搜索 | Ctrl+Shift+C / Ctrl+K / Ctrl+Shift+K |
| 3D Scene 平移视图、平面移动、绕 Y 旋转、等比缩放、聚焦 | Q / W / E / R / F |
| Inspector 搜索（已选中 GameObject） | Ctrl+Shift+F |
| Inspector 位置、旋转 Y、缩放或颜色输入框的属性菜单 | Shift+F10 或菜单键 |
| 使用指引 | F1 |
| 项目设置 / 构建配置（首包、热更） | Ctrl+, / Ctrl+Shift+B |
| 保存、撤销、重做、构建 | Ctrl+S / Ctrl+Z / Ctrl+Y / Ctrl+B |
| 嵌入单人播放或停止 / 暂停或继续 / 单步 | Ctrl+P / Ctrl+Shift+P / Ctrl+Alt+P |
| 独立运行 / 双开（需确认） | F5 / F6 |

嵌入播放面向带 gameplay 的原生 GPU 工程。不要打开不可信的项目代码执行预览。文本输入、搜索弹层和图片编辑有独立输入上下文。Scene 的槽位展示不等同于游戏真实运行。这里不声明完整快捷键映射、快捷键重绑定、任意停靠或与 Unity 的相似度百分比。

## 项目业务扩展

[工具栏示例](../examples/Editor/Extensions.wang) 演示下拉菜单、视图按钮和项目命令。把需要的 `@Editor.Toolbar` 函数合并到项目入口，保存后由可信会话自动更新。详见[按钮位置、分组和独立命令](toolbar.md)。

## 图片和日志

Project 列表与网格显示缩略图；单击图片仅选中，按 Space 在 Inspector 预览，支持 RGB 和单通道检查。`.texture.json` 也可显示缩略图，但工作区将它作为 JSON 文档处理，双击或 Enter 交给外部编辑器。格式和大小上限见 [图片与纹理](browser.md#图片与纹理)。

双击 Project 下 assets 中的 PNG（或选中后按 Enter），或进入 **Assets → Sprite import / 9-slice**。可设四边、Pixels / Unit、轴心千分比、拉伸或平铺、中心填充、点或双线性采样。**Revert** 放弃草稿，**Apply** 检查冲突后写入相邻的 `.sprite.json`，不改原图。编辑器可预览，BlackEngine 提供 `src/ui/Slice.wang` 与 `SpriteDraw.wang` 软件绘制接口，尚不等于全平台运行时自动取用旁车的 GPU 导入链。

Console 支持滚动、搜索、级别过滤与相邻重复折叠。最多保留 4096 行，单行上限 2048。磁盘只记录固定的诊断事件，不镜像 Console。超过 5 MiB 或本地日期变化时，下一次写入前滚动，保留 7 份归档。见 [日志路径与限制](journal.md)。

## 回归入口与本机证据

在 Editor 根目录用 PowerShell 7 执行：

```powershell
pwsh -NoProfile -File tests/browser.ps1 -AllowForeground
pwsh -NoProfile -File tests/inspector-search.ps1
pwsh -NoProfile -File tests/texdecode.ps1
pwsh -NoProfile -File tests/texture-workspace.ps1
pwsh -NoProfile -File tests/settings.ps1
pwsh -NoProfile -File verify-fonts.ps1 -App "$env:LOCALAPPDATA/BlackEngine-Editor"
pwsh -NoProfile -File verify-review.ps1
pwsh -NoProfile -File verify-solo.ps1
pwsh -NoProfile -File verify-duo.ps1
pwsh -NoProfile -File verify-duo.ps1 -Sprites
```

Windows x64 / RTX 5070 Ti 本机证据（build 产物不提交）：

- 安装版 `build/installed-final/scene.png`，与 dist 预览逐字节一致；示例 models 612644 B → 598.3 KB。两种字体各通过 95 个可打印 ASCII 和 6763 个 GB 2312 汉字检查，GDI 读取的字节摘要与 TTF 一致。安装副本缺失 Serif 时与 Sans 基线回读完全一致，完整两种字族输出不同，见 `build/faces-9cc4db3d8f1c4a54908231420358cceb/hashes.json`。
- `build/review-47934e3b9d0f4b7b93590358d6b27e30/`：中英文、换字体、菜单、九宫格及控制台；10 万行环形缓冲插入本次 73 ms，不是渲染或磁盘性能。
- `build/solo-1be7fce83fbf48a0b9da6300cdba57e4/`：单开暂停、单步、继续与关闭。2D、3D 双开的独立输入和存档验证分别见 `build/pair-5e46a2a362b84cc7beeb70f9e19ea26c/`、`build/pair-dc4603f75eda4a1fb2892d5e67af9a00/`。
- 从开始菜单打开安装版。Agent 可只读查阅安装目录的 Sources 和 release.json；以安装包摘要配对，不假定已有公开 Git 标签。

## 伤害飘字与小游戏

从 BlackEngine 目录运行（使用新建项目名，不覆盖旧工程）：

```powershell
pwsh -NoProfile -File tools/new-damage-game.ps1 -Arcade -Project ../BlackEngine-Projects/CharmArena
```

打开新项目的 Scene。Inspector 显示 BMFontComp233，点击 Object 切回普通属性。普通 Demo2D 和 3D 项目不会显示此组件。

- 在 Project 中把 assets/damage.prefab 拖到 Hierarchy 的目标对象；也可以先选一个对象，点击 Attach。节点 ID 控制组件归属和启用状态，伤害数字的位置由实际命中点决定。
- 从 Scene 图集拖一个精灵到数字槽。单击槽位可以反查图集格号。拖动时按 Esc 取消。白天与夜间共用格号。时长按模拟 tick 计算，颜色填六位大写 RGB。
- 点击 **Punch** 试命中弹放，**Arc** 看左右抛出，**Bounce** 看连续回弹。**Wave** 和 **Burst** 对多位数更明显，另有 **Rise** 和 **Shake**。**Tween %** 填 25–200 的整数，Ticks 控制时长。点击进度条定位，Play 暂停或继续，Step 前进一帧，0.5× 慢放，233 / 1 切换示例。仅控制预览不会修改预制体。
- 预览使用随 Editor 编译的可信Wang 采样器、参考字号和当前数字图集，不执行业务脚本。它展示单次普通伤害，不模拟战斗中的连击分层、暴击覆盖、遮挡或治疗。自定义动画以玩家为准。旧版无 tween、power 的预制体不自动升级；迁移见 [组件说明](../../BlackEngine/docs/damage-game.md)。
- 复制 src/BMFontComp233.wang，保留游戏侧 Pool、create、hit、tick、emit 接口。新版另保留 configure、标记及同目录 damage_motion.wang；使用 BattleNumberHelper 时保留 present 接口与标记。把新脚本从 Project 拖到 Script。打开 Inspector 不执行工程代码，执行 Play 或构建前请先确认代码可信。
- 组件面板的 Undo、Redo 和 Save Prefab 只处理当前预制体。若场景本身也有改动，先切到 Object 保存场景，再保存组件。外部冲突时保留草稿；Revert 再确认才会放弃未保存数据。重新启动 Play 以使用新绑定。这是项目级数字组件，不是通用 .fnt 导入器。

### 微信与抖音

文件 → 平台构建设置 → WeChat Mini Game 或 Douyin Mini Game → Export Mini Game。仅支持 Demo2D gameplay。两端只导出平台原生 WebGPU，宿主缺少可用设备会停止启动，不切换 WebGL；旧引擎须先更新。当前会话的 Build / Ctrl+B 使用选中平台，Play 仍为 Windows 本机预览。切回 Windows x64 即可恢复 PC 构建。没有 App ID 不会代填，导出仅供本地开发；在 Console 找到 output，导入相应开发者工具。依赖、应用标识、体积和验证说明见 [小游戏导出](../../BlackEngine/docs/mini-games.md)。

验收：主窗口默认最大化，在 1920×1080 客户区检查两种导出面板、图集和 Inspector。运行 `pwsh -NoProfile -File tests/damage_ui.ps1 -TargetsOnly -Arcade` 可在独立工程验证两个实际导出和脏数据拦截。前台拖放、撤销和重开另用 `pwsh -NoProfile -File tests/damage_ui.ps1`，运行时需保持 QA 窗口位于前台。单 Game 合成检查用 `pwsh -NoProfile -File verify-solo.ps1 -Damage`。

## 视图与命令速查

- 顶部中间只有播放/停止、暂停、单帧。右上角显示当前布局名，点击切换布局。放大镜或 Ctrl+Shift+K 打开命令搜索。图标提示显示在状态栏，冲突和授权提示优先。
- File 管保存、从磁盘重载和构建；Edit 管撤销/重做；Assets 管精灵与九宫格；Tools 管检查、测试、验证、回放、热更与停止任务。Component 复用选中对象的变换和基础色上下文菜单及属性搜索，不提供任意脚本组件的自动加载。
- Hierarchy 默认名称单列，标题右侧 ⋮ 切换 ID、类型、角色列，隐藏后仍可按这些字段搜索。3D Scene 的相机与辅助显示在页签右侧，工具手柄在视口左侧。2D 图集独立，不把透视设置套到 Game。
- 新工程没有内置的业务工具。项目自定义入口看 [视图与 Inspector 命令](toolbar.md)、[属性规则](inspector-rules.md)。无窗口验证看 [headless](headless.md)。

## `.aseprite` 预览与 `~` 忽略（2026-12-20）

- 精灵导入扫描同时收录 `assets/` 下的 `.png` 与 `.aseprite`；以 `~` 结尾或在路径中带 `~` 目录段的名称按 Unity 习惯忽略。
- 选中 `.aseprite` 时，编辑器使用 `packages/wang-aseprite` 解出第 0 帧、`src/core/Png.wang` 编码 PNG，并原子写入 `build/editor-aseprite/<sha256(asset)>.png` 后交给现有 `gui.texture` 预览；每次重新选中都会重写缓存，源 `.aseprite` 不被修改，`.sprite.json` 侧车规则不变。
- 运行 `cd editor && wang check src/main.wang` 通过；VM 测试 `cd editor && wang run tests/AsepritePreview.test.wang -- <disposable-root>` 输出 PNG 86 字节且 SHA-256 与 `aseprite-import` 一致（`4ff93496...ecec723`）。Windows GUI 验收仍待桌面真机。
