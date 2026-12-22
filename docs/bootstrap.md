# BlackEngine 桌面工具链首启

[预编译编辑器](desktop-distribution.md)可以直接打开。需要创作工具链时，从安装根目录使用 PowerShell 7.7+，并保留制包方提供的 `bootstrap/<target>/runtime.json`。

## 编译器从哪里来

- 安装版的 `Get-Wang` 优先识别随包清单，按清单核验私有编译器和 GUI 后才返回路径。外部 `WANG_EXE` 或开发机同级源码不能替换随包编译器。已声明的应用在脚本调度前单独核对摘要。清单缺失或校验失败时修复安装或用匹配的受信内容重新准备。
- 源码树优先使用当前入口显式接收的 `-Wang` 或 `-WangExe`，其次使用 `WANG_EXE`，默认只取 `../wang/target/release/wang`，Windows 为 `wang.exe`。无效路径、缺少 Release 或所需能力不受支持时直接报错，不搜索 PATH、debug 或历史编译器。开发依赖仍用 `tools/prepare-gui.ps1` 和锁定的 GUI Git 缓存。
- 制包方的 `tools/bootstrap.ps1 -Action Stage` 要求显式传入 `-Wang`。`Prepare` 和 `Verify` 不接受编译器参数。镜像只能补齐受信清单指定的文件。

## 使用安装包

完整安装包可以断网准备。常规命令使用安装目录下的入口，`--verify` 只检查已有工具链。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 setup --offline --jobs 2
pwsh -NoProfile -File ./tools/be.ps1 setup --verify
```

`be setup` 读取 `BLACKENGINE_RUNTIME_ROOT`（用户私有绝对路径）、`BLACKENGINE_MIRROR` 和 `BLACKENGINE_OFFLINE=1`。`BLACKENGINE_BUNDLE` 仅用于显式指定可信的本地目标目录，须为含 `runtime.json` 的绝对路径。需要单独指定输入或缓存目录时可以直接调用下层入口，显式传入 `-Bundle`、`-Root`、`-Mirror` 和 `-Offline`。

```powershell
pwsh -NoProfile -File ./tools/bootstrap.ps1 -Action Prepare -Offline
pwsh -NoProfile -File ./tools/bootstrap.ps1 -Action Verify
```

`Prepare` 优先检查已准备的版本，再使用随包文件。默认写入当前用户的 `LocalApplicationData/BlackEngine/toolchains`，可用 `-Root` 指定私有可写位置。安装目录可以只读。首次准备不调用 Wang、Git 或编译器链接工具，也不修改系统环境。成功返回一行 JSON。宿主可使用其中的 `wangExe`、`wangHome` 和 `guiRoot`。每次调用检查编译器字节及解包后的 GUI 文件树，命中时 `cacheHit=true`。

缺失资产时可显式指定本地镜像目录或 HTTPS 镜像基址。镜像目录应直接包含清单指定的两个文件。地址示例仅表示格式。

```powershell
pwsh -NoProfile -File ./tools/bootstrap.ps1 -Action Prepare -Offline -Mirror "/absolute/path/to/local-mirror" -Jobs 2
pwsh -NoProfile -File ./tools/bootstrap.ps1 -Action Prepare -Mirror "https://mirror.example.org/blackengine/build-1/" -Jobs 2
```

`-Jobs` 和 `--jobs` 取 1 至 4，默认 2。当前只有 GUI 压缩包和 Wang 可执行文件两项，最多两项同时传输。1 表示串行。随包文件齐全且未指定镜像时保留本地直接复制路径。显式本地镜像使用异步文件复制，HTTPS 可并行获取。两项都结束后按 GUI、Wang 的顺序返回 `assets` 或报告失败。缓存命中返回空 `assets`，不重复传输。指定本地镜像时，目录必须存在，即使命中缓存也会检查镜像参数。

未指定镜像且允许联网时，缺失的包按清单版本从 GitHub 的 `neko233-com/BlackEngine/releases/download/v<release>/<file>` 请求。镜像只提供内容，不能替换安装清单。HTTPS 镜像需直接提供文件，不支持跳转、URL 内的凭据或查询串。每个下载限制为三分钟，并严格核对字节数和 SHA-256。离线模式禁止 HTTP 请求。损坏的本地安装文件会报错，可显式指定与安装清单匹配的镜像重新准备。失败后可原命令重试。同一份清单按摘要加独占文件锁。已有写入者占用时，另一次准备会报错，可在前一次结束后重试。不同清单各自维护选择指针。

新目录通过检查后，安装器在同一缓存内原子替换对应的 `.current` 文件。替换抛错时，只把本次刚创建的目录移回私有暂存区清理。先前版本和同一清单下其他已准备的目录都保留。此处覆盖正常 I/O 异常，未验证强制终止或掉电后的孤立目录清理。

`setup` 只准备本地受信清单中的编译器与 GUI。可选的 `WangFetch` 服务于独立 Wang 源码依赖。它的 HTTP(S) Git 仓库地址、提交固定值和批次清单不参与工具链镜像选择。

`Verify` 仅读取。发现安装清单缺失、发布目标不符、GUI 锁不符或已声明的桌面应用损坏时，请从受信安装介质恢复这些文件。镜像不分发桌面应用、锁或脚本。

## 制包与宿主衔接

制包主机需有已审查的本机 Wang、Git 和经过 `editor/wang.lock` 验证的 GUI 缓存。`Stage` 只接受全新目录，不执行传入的程序。它会校验本机 64 位单架构二进制的目标头，保留锁定的 GUI 源码、字体、许可证与字体清单。发行系统负责认证安装包与其中的锁。不要把外部下载目录指定为可信的 `-Bundle`。

```powershell
. ./tools/resolve-gui.ps1
. ./tools/bootstrap/runtime.ps1
$out = Join-Path $staging 'bootstrap' (Get-BeBootstrapTarget)
$apps = @{ editor = @{ path = $editorExe; sha256 = $reviewedEditorHash } }
& ./tools/bootstrap.ps1 -Action Stage -Root $out -Wang $trustedWang -Apps $apps
& ./tools/bootstrap.ps1 -Action Prepare -Bundle $out -Root $privateCache -Offline
```

桌面应用可选名称为 `editor`、`probe`、`reef`、`dungeon`、`pet`、`model`、`mmd-inspect` 和 `fetch`。模型预览通常同时需要 `model` 和 `mmd-inspect`。`fetch` 对应安装目录的 `bin/WangFetch` 或 `bin/WangFetch.exe`。每项须提供独立核对过的 SHA-256。编辑器和运行环境探针也可分别传 `-EditorExe ... -EditorSha256 ...`、`-Probe ... -ProbeSha256 ...`。只复制显式传入的本机程序。项目数据、场景、编辑器依赖、平台库和原生编译环境由各自的宿主准备。这里不会把探针或测试代码写入游戏 Player。

加载 `tools/resolve-gui.ps1`、`tools/bootstrap/runtime.ps1` 与 `tools/bootstrap/apps.ps1` 后，`Get-BeBundledApp -Name probe` 可在不准备 Wang 的情况下校验并返回 `path`、`sha256`、`target`。未声明的入口返回空值，已声明却失配会报错。使用 `Invoke-BeProcess` 传递独立参数，探针可复用 `tools/desktop-runtime.ps1 -Probe ... -Sha256 ...`。

安装树中的 GUI 按路径消费。Wang 对 Git 依赖会检查真实 Git 工作树，即使离线也需要 Git。安装版构建隔离副本时，应通过 `Get-BeBundledGuiRoot` 验证后沿用 `ConvertTo-BeGuiPath`，保留原仓库的依赖与锁。预编译桌面程序无需本机编译；开发时从源码生成原生应用可能仍需宿主的 `cc` 和平台 SDK。

## 定向复验

在源码仓选择对应入口。第一条用占位文件检查源码、编辑器和演示工程的编译器选择，包括拒绝无效覆盖值、失败后恢复环境，不执行编译器。第二条暂存真实 Full，并在空工具搜索路径、隔离用户目录下运行首启检查。

```powershell
pwsh -NoProfile -File ./scripts/test-wang-resolver.ps1
pwsh -NoProfile -File ./tools/test-desktop-ready.ps1
```

2026-12-22，[M4 桌面验收](desktop-distribution.md#m4-桌面验收)使用 Wang 1.0.0 并额外选择 `-Context` 和 `-Model`。首次 `setup --offline --jobs 2` 与随后 `setup --offline --verify` 共 373 ms，后者命中缓存。随包与私有编译器的 SHA-256 都匹配暂存输入。安装版同时收到无效的 `WANG_EXE` 和 `-WangExe`，仍返回已核验的私有路径。另行执行的源码选择测试通过。

只改镜像或应用校验时，按影响选择下列入口。

```powershell
pwsh -NoProfile -File ./tools/test-bootstrap-transport.ps1
pwsh -NoProfile -File ./tools/test-bootstrap.ps1
pwsh -NoProfile -File ./tools/test-bootstrap-apps.ps1 -Probe $localProbe -ProbeSha256 $reviewedHash
```

[双文件回环测试](../tools/test-bootstrap-transport.ps1)用[本地 Wang 监听器](../tests/BootstrapOverlap.wang)保留第一个连接，等第二个客户端也送达 TLS 握手首字节后才关闭两者。macOS arm64 下，空 PATH 子进程报告两个有序下载错误。整轮仅观测到两个并发握手，离线拒绝及随后命中缓存均未新增连接。重试使用本地文件镜像，两个结构样本都通过摘要校验。测试还确认同摘要锁冲突时拒绝第二个写入者，模拟选择指针替换失败后无本次残留，旧版本和同摘要的已有目录仍可核验。测试未安装证书或更改 HTTPS 校验，也未验证 HTTPS 成功传输正文。

macOS arm64 已在受管临时目录验证离线首次准备、缓存复用、双文件本地镜像的顺序回报、限额拒绝、镜像错误与修复、错误平台和锁、链接、重复键、长度越界和同长度损坏。清空工具搜索路径后，真实 GUI 的停靠布局与命中测试在 VM 通过 1 项。显式提供本机 `/usr/bin/cc` 后 native 通过 1 项。严格检查覆盖 11 个模块。无 Wang、Git、cc 搜索路径时，本地预编译探针 `--status` 返回 `AppKit/CGL`。该命令未创建图形上下文。这里未验证 Windows、Linux、实际 HTTPS 工具链镜像、签名安装包或各可选应用的完整启动。公共 Git 仓库的 HTTPS 拉取另有独立验收。
