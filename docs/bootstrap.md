# BlackEngine 桌面工具链首启

[预编译编辑器](desktop-distribution.md)可以直接打开。安装版根目录的原生 `be` 使用 Wang 实现，和编辑器共用[下载中心](desktop-distribution.md#下载中心)。保留制包方提供的 `bootstrap/<target>/runtime.json`。

## 运行与编译

桌面 Editor 是已编译的本机应用。打开编辑器和编辑场景不需要 Wang，也不会下载 wang-gui。界面代码已经编进 Editor。引擎还保留了一份按 `editor/wang.lock` 固定的 GUI 源码，供本地编译工具和演示使用。它由 wang-gui 仓库独立维护，随引擎一起提供。

首次启动在后台准备 Wang。可用 `./be download status wang` 检查，或用 `./be download install wang --mirror /absolute/path` 从包含官方原始归档的目录安装。以下命令可直接在安装根目录执行。

```sh
./be wang status
./be wang download
./be wang verify
./be setup --offline
```

`wang status` 和 `wang verify` 只读。`wang download` 单独下载编译器发行包并核验 SHA-256，不装系统服务，不改 PATH。官方地址由 `editor/wang-release.json` 中的目标、版本和文件名确定。macOS 与 Linux 读取 tar.gz，Windows 使用 MSI 管理提取。先核对归档，再核对编译器和发行记录声明的宿主库。遇到错误不会替换已验证的文件。

`be setup` 准备或复用编译器。`be setup --verify` 校验已安装的 Wang。默认缓存位于用户的 `LocalApplicationData/BlackEngine/toolchains`，可用 `BLACKENGINE_RUNTIME_ROOT` 指定绝对路径。不同引擎版本可以复用相同目标和编译器哈希的缓存。每个运行时清单使用独立的准备目录和选择指针。安装目录可以只读。

### 离线与镜像

设为 `BLACKENGINE_OFFLINE=1` 或传入 `--offline` 即可禁止下载。可先在有网络的机器准备官方发布的原始归档，再指向存放归档的本地目录。也支持使用已解包且匹配版本的编译器目录，macOS 和 Windows 需一并提供对应的宿主库。

```sh
./be wang download --offline --mirror "/absolute/path/to/wang-release"
./be setup --offline
./be setup --offline --verify
```

可设置 `BLACKENGINE_WANG_MIRROR` 指向包含官方编译器与 SDK 归档的本地目录或 HTTPS 基址。单次 `--mirror` 优先。镜像中的文件名和摘要必须与发布记录一致。随包 GUI 源码缺失时需修复安装，它不会由镜像替换。

源码仓中的 `Get-Wang` 仍优先使用显式路径或 `WANG_EXE`，默认只取 `../wang/target/release/wang`，Windows 使用 `wang.exe`。在源码仓执行 `be wang download` 将固定版本准备到同级 Wang 仓库的 `target/be-toolchains`，不改变已有开发编译器的选择。如需使用下载的编译器，可把返回的 `wangExe` 显式设为 `WANG_EXE`。

## 制包与宿主衔接

制包主机需有已审查的本机 Wang、Git 和经过 `editor/wang.lock` 验证的 GUI 缓存。`Stage` 只接受全新目录，不执行传入的程序。它会校验本机 64 位单架构二进制的目标头，使用 `-SplitCompiler` 时只归档 GUI 源码。Full 在 Editor 旁保留一套私有字体和许可。未指定该开关的旧式离线工具链仍可读取。发行系统负责认证安装包与其中的锁。不要把外部下载目录指定为可信的 `-Bundle`。

```powershell
. ./tools/resolve-gui.ps1
. ./tools/bootstrap/runtime.ps1
$out = Join-Path $staging 'bootstrap' (Get-BeBootstrapTarget)
$apps = @{ editor = @{ path = $editorExe; sha256 = $reviewedEditorHash } }
& ./tools/bootstrap.ps1 -Action Stage -Root $out -Wang $trustedWang -Apps $apps -SplitCompiler
& ./tools/bootstrap.ps1 -Action Prepare -Bundle $out -Root $privateCache -Offline -Mirror $localWangRelease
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
