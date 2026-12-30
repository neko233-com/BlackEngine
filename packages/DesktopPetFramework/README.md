# DesktopPetFramework

独立 Wang 库。核心没有窗口依赖，示例与编辑器锁定同一个 wang-gui 稳定版标签和提交。原创角色 Cinder 由圆弧、三角形和渐变组成，眼睛、尾巴、脚步和挥手按同一个逻辑时钟绘制。

## 运行

从 BlackEngine 根目录用 pwsh 7 执行。示例用已有 Wang GUI 本机缓存，首次使用需先按仓库说明准备精确的 GUI 标签与锁。选择一种模式运行。无参数和 `--status` 只报告代码路径与会话环境，不连接显示服务。

| 参数 | 行为 |
| --- | --- |
| `--smoke` | 无窗口验证 Cinder 三种姿态、命中与 Win32 / X11 区域编码。 |
| `--hd` | 1920×1080 横屏原生普通窗口。拖动角色，轻点挥手，滚轮缩放。 |
| `--desktop-shaped` | Win32 或 Linux X11 的二值轮廓浮窗。支持拖动、轻点、滚轮缩放。两端实机待验。 |
| `--desktop` | macOS 透明浮窗。角色主体之外透传鼠标，拖动期间保留捕获。 |
| `--desktop-solid` | 同一浮窗，关闭鼠标穿透。 |
| `--proof-hd`、`--proof-desktop` | 最多 36 帧或 3 秒，只读取本窗口 GL 后备缓冲。第二个参数可指定一个新的 PNG 输出路径。 |

普通窗口的 1920×1080 初始布局和缩放后的位置校验已在 VM / native 通过，窗口回读未验证。浮窗初始尺寸仍为 200×200。普通模式可右键退出，窗口能收到键盘事件时也可按 Esc。60 秒或 3600 帧自动退出，外部守护另设超时。预览创建自己的原生窗口，可能获得焦点。不安装、不注册开机启动、不保存桌面图像。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$env:WANG_HOME = (Get-Item examples/ChronoArena/build/wang-home).FullName
$mode = '--smoke'
$demo = (Get-Item packages/DesktopPetFramework/demo).FullName
$run = New-BeRunCache
try {
    Push-Location $demo
    try {
        $build = Invoke-BeBuildBin -Wang $w -Entry 'main.wang' -Root $demo -OutDir (Join-Path $run.FullName 'out') -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 120 -SlotWaitSeconds 30
        Invoke-BeProcess $build.Exe.FullName @($mode) 75 -SlotWaitSeconds 30
    } finally { Pop-Location }
} finally {
    Close-BeRunCache $run
}
```

## 宿主接入

1. 调用 `Displays()`，用 `Add(id,x,y,w,h)` 添加可见工作区。坐标为逻辑点，向右、向下递增，支持负原点。最多 32 个屏幕，每边 100 至 65536 点，ID 不重复。
2. 调用 `New()`，通过 `Restore(screens,id,x,y,percent)` 恢复。画布 200 点，支持 50% 至 200%。显示器缺失时选择离角色中心最近的工作区。显示器拓扑变化时调用 `Reconcile`，有效位置不丢拖拽。主机负责释放已取消的系统捕获。
3. 使用同一屏幕坐标调用 `Down`、`Move`、`Up`。累计离开按下点至少 4 点视为拖拽。宿主丢失焦点或捕获时调用 `Cancel()`。用 `PassThrough` 决定是否穿透，按角色头、耳、身体计算，尾巴、阴影和星点不占交互区域。
4. 将单帧经过的微秒传给 `Advance(screens,elapsedUs)`，或直接按固定 60 Hz 调用 `Step(screens)`。两种推进方式选一种。每次 Advance 最多追 8 步，`dropped` 记录跳过的步数。宿主可调用 `Pause(true)`，恢复时重新取时间基线。

macOS 适配器 `src/AppKit.wang` 只在主线程使用。调用者提供专用于本次预览的 NSWindow 与 NSOpenGLContext。配置失败或退出时调用 `Close()`，再由窗口创建者销毁窗口。鼠标穿透是轮询更新的整窗属性，快速越过轮廓时存在一帧误差。普通窗口模式的命中测试只控制角色行为，不向其他应用转发消息。

## Win32 与 X11 轮廓浮窗

选择 `--desktop-shaped` 时，[预览宿主](demo/Shaped.wang) 只接管本次预览创建的一个 200×200 小窗。GUI 继续负责绘制、按键、鼠标捕获和关闭。宿主复用角色的圆形、椭圆和三角形绘制命令，[逐行合并](src/WindowShape.wang) 互相接触的区间，保留尾巴与身体间的空隙。上限为每行 16 段、最多 400 行。缩放、点击和动画都使用同一逻辑时钟。

| 项目 | Windows | Linux X11 |
| --- | --- | --- |
| [Win32 适配器](src/Win32.wang) / [X11 适配器](src/X11.wang) | 核对创建线程、窗口 DC 和当前 WGL DC | 核对当前 GLX Display、Drawable 与锁定 GUI 的 XID，要求 libXext 和 SHAPE |
| 边框与位置 | 主屏工作区，无边框弹窗，申请置顶且移动时不激活 | 默认 X 屏幕根坐标，隐藏再映射本窗口，首次抬高，不保证持续置顶 |
| 形状 | [ExtCreateRegion](https://learn.microsoft.com/en-us/windows/win32/api/wingdi/nf-wingdi-extcreateregion) 和 [SetWindowRgn](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setwindowrgn) | [X11 SHAPE](https://www.x.org/releases/current/doc/xextproto/shape.html) 的 Bounding 区域，小端 LP64 |

两端均不提供逐像素半透明。轮廓外由系统裁掉，实际点击穿透待验。轮廓内只有 `Pet.Hit` 接受的部位能发起交互，装饰部分可能挡住下方应用的点击。拖动期间沿用 GUI 指针捕获。X11 根坐标不扣除面板，也不枚举独立显示器。原生 Wayland 不可用，检测到 Wayland 会话或缺少 DISPLAY 时拒绝轮廓入口。没有向其他程序注入消息、修改显示设置或安装启动项。

## 验收记录

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$test = 'packages/DesktopPetFramework/tests/DesktopPet.test.wang'
Invoke-BeProcess $w @('check',$test,'--ownership') 45
Invoke-BeProcess $w @('test',$test,'DesktopPet') 45
Invoke-BeProcess $w @('test',$test,'DesktopPet','--native') 60
Invoke-BeProcess $w @('check','packages/DesktopPetFramework/demo/main.wang','--ownership') 60
$shape = 'packages/DesktopPetFramework/tests/WindowShape.test.wang'
Invoke-BeProcess $w @('check',$shape,'--ownership') 45
Invoke-BeProcess $w @('test',$shape,'--strict','-j','1') 45
Invoke-BeProcess $w @('test',$shape,'--strict','--native','-j','1') 60
```

2026-12-22，Apple M4，严格检查通过。5 个无窗用例各通过 VM 与 native。先复现短工作区缩放后 x 为 400，修复后为 480。另复现同一布局刷新误取消拖拽，修复后仅在工作区丢失或越界时恢复。窗口采样先于最后的同布局刷新修复，刷新路径只在无窗口测试验证。

| 窗口 | 实际读回 | 退出 |
| --- | --- | --- |
| 原普通窗口 1280×720 | 921600 个非黑像素，RGBA CRC32 2853392184 | 36 帧，47 tick，跳过 13 步 |
| macOS 200×200 | 20478 个非透明像素，角落 alpha 0，中心 255，RGBA CRC32 3602696085 | 36 帧，39 tick，跳过 0 步 |

采集包含一次同步 PNG 编码，不能据此测帧率。CRC 记录单次动画取样。AppKit 读回一个工作区、无边框、浮动级别 3、非不透明窗口和 `ignoresMouseEvents` 开关两种值。CGLSetParameter 返回 0，CGLGetParameter 返回 10005（无有效 drawable），另在层托管视图上核验 CALayer 的 opaque 为 false。最终桌面合成、真实点击穿透、实体拖拽与双屏热拔未验证。

追加的轮廓入口在 macOS 只运行无窗验收。测试与 demo 共用当前锁，demo 22 模块通过所有权检查。[窗口形状用例](tests/WindowShape.test.wang) 在 VM 与 native 各通过 3 项。原生 `--status` 和 `--smoke` 均成功，后者核对已知区间的 RGNDATA、XRectangle 字段顺序，以及待机、挥手、行走三种姿态，最多 540 个矩形。此批未打开任何窗口，未验证 Win32 或 X11 实际调用、窗口管理器行为、渲染结果和输入。

## 当前 Wang1.0.11 纯模型验收 / Current pure model scope

官方 Wang1.0.11 CWANG=0，BlackEngine >=0.5.0。根包 `src/DesktopPet.wang` 是无依赖的逻辑工作区/位移/时钟/缩放/状态模型；`src/WindowShape.wang` 计算调用者提供的合成轮廓与指针坐标数据，不连接真实桌面。只对这两个纯模型及原5+3用例进行验证。AppKit、Win32、X11 原适配器、旧 GUI demo/旧锁未迁移、未运行，以上早期窗口案例仅作历史记录。

实际 Mac ARM64 官方严格检查：核心25函数/1模块、形状39/2，零诊断；原8用例各通过 Source/WBC/native（24次实际执行，无跳过/失败/不支持）。仅四次官方语义导入重命名34区间；第三次预览因链接图中已存在 DesktopPet 标识符被 E_REFACTOR_NAME 拒绝（保留原始凭证），后续改用本地 PetModel/WindowShape 精确别名并全部成功。Manifest 恢复原字节，其余源码、注释/字符串和原断言保持不变。实际凭证 `bc347890139072dcd5ec92e7f20303a018ba621ed8857448be03b50f736aaeda`。独立分支命名核心安装实际通过 [run52863196380](https://github.com/neko233-com/BlackEngine/actions/runs/52863196380)，strict26/2 零诊断，合成逻辑工作区/限位/缩放代表 Source marker；单行官方v3锁 `c75f7c6f7c605f10841f8c501fd1b635468c49cf2ae682a5b4aeb8f83249db4f`，凭证 `3f290cad633545322060e66b6b92660d706d7cddd4bec0a36f6d39a6f182b8a7`。稳定源码 [DesktopPet model0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/desktop-pet-model-v0.1.0) 指向同一已验提交246459c0，未单独重复执行 tag 安装。无真实桌面、窗口、截图、设备、GUI/渲染或外部宠物操作。

Current exact official Wang1.0.11 CPU-only model qualification covers existing core5 and WindowShape3 cases, each Source/WBC/native. Strict core25/1 and shape39/2 zero. Only official semantic import aliases changed; exact initial name collision retained, then unique local alias accepted. Linked historical provider/demo graph remains held, not a claim of actual desktop capture, window, pet, physical input or renderer support.

```bash
# From packages/DesktopPetFramework, exact official Wang1.0.11
wang check . --ownership --json
wang check src/WindowShape.wang --ownership --json
wang test tests/DesktopPet.test.wang --strict -j1 --result-json
wang test tests/WindowShape.test.wang --strict -j1 --result-json
# For each test file, select --wbc --result-json or --native as needed.
```
