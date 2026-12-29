# 桌面运行环境自检

[原生探针](../editor/tests/DesktopRuntimeProbe.wang) 验证桌面图形依赖。预编译探针可单独部署，运行时无需 Wang 编译器、Git、GUI 源码、PowerShell 或 OpenGL SDK。图形 API 由操作系统和驱动提供。请检查 JSON 中的 `ok` 和 `code`，不能只看进程是否正常退出。

## 开发机与安装自检

在引擎根目录运行。源码模式使用本机 Wang、编辑器已有的 [GUI 锁](../editor/wang.lock)、`Get-BeGuiRoot` 和严格所有权构建缓存。不下载、不安装。

```powershell
$report = pwsh -NoProfile -File ./tools/desktop-runtime.ps1 | ConvertFrom-Json
$report | Select-Object ok,code,recovery,gui,guiResolver,session,context,readback,probe,sha256
pwsh -NoProfile -File ./tools/desktop-runtime.ps1 -Context
```

准备安装介质时，`probe` 指向专用构建目录的自检程序。编译器按编辑器清单命名文件，打包时应单独命名为 `DesktopRuntimeProbe`，Windows 加 `.exe`，不要覆盖编辑器。将最终二进制的摘要纳入可信发布清单，签名等改写操作后要重算。这里未修改安装器。

[桌面发行目录](desktop-distribution.md)中的 `pwsh -NoProfile -File ./tools/be.ps1 doctor` 使用已核验的预编译探针。也可直接执行受信任的 `DesktopRuntimeProbe --status`，在 macOS 另用 `--context`。可选的 [PowerShell 入口](../tools/desktop-runtime.ps1) 接受安装器提供的路径和受信任摘要，不要从待验证的文件临时生成期望值。

```powershell
pwsh -NoProfile -File ./tools/desktop-runtime.ps1 -Probe $exe -Sha256 $trustedDigest
pwsh -NoProfile -File ./tools/desktop-runtime.ps1 -Probe $exe -Sha256 $trustedDigest -Context
```

### 状态与上下文

默认调用 `--status`。探针核对平台库和代表性符号，Linux 还检查显示服务。预检成功后，探针再通过锁定 GUI 的加载器解析 `glGetString`。这些检查不开窗口，结果中的 `context` 和 `readback` 仍为 `untested`。

[DesktopGL.Available](../src/graphics/DesktopGL.wang) 按引擎的依赖表临时打开库、查询导出并释放句柄。库或导出不存在时返回失败，探针可继续查下一项。Windows 只在系统目录查表中的 DLL。实际解析 GL 函数时，Windows 先查 `opengl32.dll` 的导出，缺失时再用 `wglGetProcAddress` 查询驱动，并拒绝无效地址。

显式上下文测试在 macOS 创建私有 CGL 上下文，使用引擎的 [BackBufferGL](../packages/BlackEngine-RenderGraph/src/BackBufferGL.wang) 分配一个 RGBA8 纹理，逐字节验证上传后的像素和透明清除后的零值，释放资源并恢复原上下文。报告 `context=current` 描述采样时状态，探针退出后不会留下当前上下文。

## 编辑器启动顺序

[编辑器入口](../editor/src/main.wang) 在进入 `Workspace` 后、创建主窗口前执行 `DesktopRuntime.Check()`。缺失依赖时报告错误码、恢复建议和缺失项。窗口创建后先用 `gui.activate` 激活上下文，再调用 `InspectCurrent()` 检查渲染器、桌面 GL 版本及必要函数。激活或检查失败时关闭已创建的窗口并报告错误，检查通过才加载字体并进入工作区。

`--startup-check` 仅检查安装与工程初始化，纯 Agent 工程命令也在进入工作区前返回。它们不触发图形预检或创建窗口，因此通过这类命令不能证明桌面窗口可用。

## 依赖与失败处理

| 平台 | 由系统或显卡驱动提供 | 另行检查 |
|---|---|---|
| macOS | libSystem、Objective-C、AppKit、CoreText、CoreGraphics、CoreFoundation、OpenGL / CGL | 兼容模式、硬件加速、离屏读回 |
| Windows | kernel32、user32、gdi32、dwmapi、gdiplus、opengl32 / WGL | 驱动必须实际支持兼容模式；opengl32.dll 存在无法证明版本 |
| Linux | glibc、X11、libGL / GLX，且需可用 X11 或 XWayland 会话 | Xft、fontconfig、GdkPixbuf、GObject 和 GLib 的运行库 |

`missingSystem`、`missingRuntime` 以 `库名!符号` 指出缺口。Linux 的 `runtime` 项是可评估随附的非驱动依赖；需另外核对架构、ABI、许可、图像加载器和传递依赖。当前没有将这些库打包。不要把系统 OpenGL 框架、驱动或其他机器的 DLL 复制进安装目录。

- `binary`、`compiler`、`gui-cache`、`build` 分别检查可信清单、本机工具链、锁定包缓存与构建输入。
- `system`、`runtime` 对应系统图形库和附加运行库。按报告的库名、符号和目标架构核对安装。
- Linux 预检先看 `DISPLAY`。依赖齐备且变量非空时，使用 `XOpenDisplay` 连接该会话，以 `glXQueryExtension` 检查 GLX，并用 `XCloseDisplay` 释放已打开的连接。`code=display` 表示没有配置显示或连接失败，`code=glx` 表示已连接但没有 GLX。检查成功为 `session=glx`，尝试连接后失败为 `failed`，未尝试时为 `untested`。
- `no-context` 表示当前线程未激活可查询的上下文。确认窗口创建成功并在渲染线程激活它。
- `pixel-format`、`create`、`activate`、`version`、`profile`、`software`、`feature`、`readback` 检查系统更新和显卡驱动。需要桌面 GL 2.1 兼容接口。识别出软件渲染器时拒绝通过。
- `unavailable` 表示当前宿主尚无独立无窗口上下文适配。已有 WGL、GLX 或 CGL 的渲染线程可调用 [DesktopRuntime](../src/graphics/DesktopRuntime.wang) 的 `const report=runtime.Check();` 和 `report.InspectCurrent()` 获取版本、渲染器及必要入口，再取 `report.JsonReport()`。该路径不读回、不交换缓冲。

## 离屏上下文 API

[OffscreenGL](../src/graphics/OffscreenGL.wang) 的 `Open()` 成功时立即在当前线程启用私有上下文。先检查 `ctx.ok`，失败时记录 `ctx.error`。没有默认可绘制表面，调用方需绑定自己的 FBO。绘制后按逆序释放纹理、着色器和 FBO，再在同一线程调用 `ctx.Close()` 并检查布尔结果。已成功释放的对象重复关闭安全。若 `ctx.Current()` 为假，须先关闭嵌套上下文。Windows 现有 WGL 路径依赖隐藏窗口，未用于无窗口检测。

使用 wang-gui 的纹理和着色器时改用 `OpenForGui()`。它创建无窗口 NSOpenGLContext，`ctx.owner` 是 GUI 资源的真实所属上下文，必须在该上下文生效时释放资源。macOS 临时原生测试在一个原始 CGL 上下文内嵌套两个 GUI 上下文，三次编译和释放 `gui.mesh_shader`，逐次验证所属对象，拒绝乱序关闭并恢复原始 CGL。安装版无 Git 构建见[离线 GUI 编译](offline-gui-overlay.md)。

## 本机证据

```powershell
. ./scripts/guard.ps1
$wang=Get-Wang
$entry='tests/DesktopRuntime.test.wang'
Invoke-BeProcess $wang @('check',$entry,'--ownership') 45 -SlotWaitSeconds 30
Invoke-BeProcess $wang @('test',$entry,'--strict','-j','1') 45 -SlotWaitSeconds 30
Invoke-BeProcess $wang @('test',$entry,'--strict','--native','-j','1') 60 -SlotWaitSeconds 30
pwsh -NoProfile -File ./tools/test-desktop-runtime.ps1
```

本轮 macOS 的 [DesktopRuntime 用例](../tests/DesktopRuntime.test.wang) 严格 VM 和 native 各 4/4。默认[验收脚本](../tools/test-desktop-runtime.ps1) 通过。[缺失依赖探针](../tests/DesktopDependencyProbe.wang) 用不存在的库和导出名触发失败，之后仍可查询已知有效符号。测试将单一程序复制到受管目录，把 `WANG_EXE` 和 `WANG_HOME` 指向不存在的位置。错误 SHA-256 被拒绝，正确摘要下的状态与源码入口一致。这次默认测试未创建上下文。

### 历史离屏证据

```powershell
pwsh -NoProfile -File ./tools/test-desktop-runtime.ps1 -Context
```

此前 Apple M4 的探针严格检查覆盖 15 个模块，GUI v0.4.0 预检通过。私有 CGL 上下文报告 OpenGL `2.1 Metal - 91.7`、`readback=rgba8`。当时 `otool -L` 列出的探针直接动态依赖仅 libSystem，其他框架按需动态解析。1×1 校验只覆盖像素数据通路。

本轮未验证 Windows WGL、Linux X11/GLX 实机、真实驱动损坏、新装系统、交互窗口及显示刷新率。
