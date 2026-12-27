# Kiri 容器验证（Linux x86 + Windows x86 MinGW/Wine）

桌面热更发布以 [Kiri](https://github.com/libracoder/kiri) 的增量结果验收。Windows x64 通过 Wine 运行 PE，Linux x64 在容器里执行。只改一个平台时加 `-Platform windows` 或 `-Platform linux`。默认并行运行两项，输出一行 JSON。每个目标只保留一份摘要，源码、镜像和工具不变时直接返回缓存结果。加 `-Refresh` 可强制重跑。容器用完即删，缺镜像、执行失败或缺少目标回执都会失败。

```powershell
pwsh -NoProfile -File ./tools/test-kiri-updates.ps1
```

这项检查不采集 GPU 像素，也不安装 MSI。Windows 的 ZIP 和 MSI 仍由 Windows 构建任务生成，macOS arm64 ZIP 在 Apple Silicon 构建。以下全套工具供首次准备镜像和排查环境问题时选用。

## CDN 实测与复用

上传适配器、AB 投递、缓存处理或相关协议改动时，在仓库根目录运行以下命令。

```powershell
pwsh -NoProfile -File ./tools/test-kiri-cdn.ps1
```

脚本使用已有的 `blackengine-kiri-linux:local`。首次运行下载并校验固定版本的 Linux x64 Node 和 rclone，随后只复制列出的测试输入到临时容器。容器关闭外网和宿主端口映射。账号、SSH 密钥和测试资源在容器内临时生成。无须授权访问生产站点。

- 真实传输覆盖 SFTP 密码、密钥及两种认证顺序，S3 兼容源站上传与下载，本地 HTTP 回读和逐字节摘要比对。
- 五家云的 rclone 参数通过本地别名验证。刷新、预热和失败中止由测试适配器验证。报告中请把这些结果与公网云账号实测分开。
- 通过后将回执保存到 `build/kiri-cdn-tools/<key>.json`。key 覆盖脚本中列举的协议、打包器、适配器、样例和测试输入。相同输入直接返回 `cached=true`，连 Docker 都不会启动。没有定时或强制重跑。失败不留通过回执。保留本地缓存目录，换机或删除回执后需要重新取得证据。
- 增加传输依赖或测试文件时同步修改脚本的 `$files` 列表。纯界面改动只跑相关 Editor 用例。需要检查 BE 主窗口时，用 `pwsh -NoProfile -File ./editor/tests/build-window.ps1`，PNG 保存在 `build/shots/`。

## 入口

```pwsh
# 全量：宿主 preflight + pull/uname smoke + Linux x86 引擎 agent 阶段 + Windows x86 MinGW/Wine
pwsh -NoProfile -File scripts/verify-kiri.ps1 -Scope All `
  -DockerContext kiri -WangExe /path/to/wang-linux-x64 -OutFile build/ci/kiri-verify.json

# 单独 scope
pwsh -NoProfile -File scripts/verify-kiri.ps1 -Scope Linux   -DockerContext kiri -WangExe ./wang-linux-x64
pwsh -NoProfile -File scripts/verify-kiri.ps1 -Scope Windows -DockerContext kiri -WangExe ./wang-linux-x64

# 静态/干跑（不触碰容器；校验 Dockerfile、smoke 源码、Wang 二进制并记录计划命令）
pwsh -NoProfile -File scripts/verify-kiri.ps1 -Scope All -DryRun -OutFile build/ci/kiri-dryrun.json

# CI dispatcher / BuildWorld（opt-in stage，不在 gate；等效 Scope All）
pwsh -NoProfile -File ci/blackengine-ci.ps1 plan -Stage kiri
pwsh -NoProfile -File ci/blackengine-ci.ps1 run  -Stage kiri
```

- `-AllowBlocked`：把宿主前提缺失记为 `status=blocked` 并 exit 0（仅诚实记账，不代表通过）。
- 结果 JSON：`scope`、`dryRun`、`status`（`passed`/`blocked`/`failed`）、`checks`、`blockedReasons`、`failedReasons`、`commands`、`versions`、`dockerMode`、`wangExe`。
- 宿主要求：`kiri` CLI、`docker` CLI（默认 context `kiri`，可用 `-DockerContext` 覆盖）；Linux 宿主还要求 `/sys/fs/cgroup` 为可写 `cgroup2`。macOS/Windows 宿主由 Kiri 自带 Linux VM 承接，不检查宿主 cgroup。

## 镜像与验证内容

| 文件 | 内容 |
| --- | --- |
| `ci/kiri/Dockerfile.linux-x86` | `ubuntu:22.04` + curl/xz/libicu70/libssl3 等运行时依赖 + PowerShell 7.7.1 linux-x64；用于容器内跑真实引擎 dispatcher |
| `ci/kiri/Dockerfile.windows-x86` | `ubuntu:22.04` + `gcc-mingw-w64-x86-64` + `binutils-mingw-w64-x86-64` + `wine64`；用于交叉编译并 Wine 执行 |
| `scripts/kiri/windows-smoke.wang` | Windows smoke 源码：循环求和并打印 `kiri-wine-ok total = 45` |

**Linux x86 scope**：构建 `blackengine-kiri-linux:local`，`--mount type=bind` 把仓库挂到 `/work`、Linux Wang 二进制目录挂到 `/opt/wang`（只读），设置 `WANG_EXE` 后在容器内执行：

```
pwsh -NoProfile -File ci/blackengine-ci.ps1 run -Stage agent -OutDir build/ci/kiri-linux-x86
```

断言容器 `uname -sm` 为 `Linux x86_64`、命令 rc=0、`build/ci/kiri-linux-x86/ci-report-agent.json` 状态为 `succeeded`。

**Windows x86 scope**：构建 `blackengine-kiri-windows:local`，容器内设 `TARGET_CC=x86_64-w64-mingw32-gcc` 执行：

```
wang build-bin scripts/kiri/windows-smoke.wang --target x86_64-pc-windows-msvc --no-plugins -o build/ci/kiri-windows-x86
```

用 `file` 断言 `PE32+ executable (console) x86-64, for MS Windows`，再用 `wine64-stable`（兼容查找 `wine64`/`wine`/`/usr/lib/wine/wine64`）以 `WINEPREFIX=/tmp/wine WINEARCH=win64 WINEDEBUG=-all` 执行，断言 stdout 含 `kiri-wine-ok total = 45`。

## 实测记录

### Mac mini（macOS 15.6 arm64，Kiri Linux VM）— 全量通过

环境：`kiri 0.3.3`、`docker 27.5.1`（context `kiri`，server `linux/aarch64`，通过 x86 模拟运行 `linux/amd64` 容器）、`pwsh 7.7.1`；Linux Wang CLI 为 19.75 MB ELF x86_64（按 20 MB 计）。

```bash
pwsh -NoProfile -File scripts/verify-kiri.ps1 -Scope All \
  -DockerContext kiri -WangExe /Users/solarisneko/Projects/wang-bin/wang-linux-x64 \
  -OutFile build/ci/kiri-macmini-all.json
# [kiri] status=passed scope=All mode=direct -> .../build/ci/kiri-macmini-all.json
```

结果：
- `pull`：`ubuntu:22.04` 拉取成功（digest `sha256:f8094bc50f643efc04935a4bc01e4050c7e117cfaefc6653c8215aa876f7762f`）。
- `run-linux-amd64`：`uname -sm` = `Linux x86_64`。
- `linux-image-build`：BuildKit 构建 `Dockerfile.linux-x86` 成功。
- `linux-x86-agent-stage`：容器内 `agent` 阶段 **13 passed, 0 failed**，dispatcher `succeeded in 16.34s`，报告 `/work/build/ci/kiri-linux-x86/ci-report-agent.json`。
- `windows-image-build`：BuildKit 构建 `Dockerfile.windows-x86` 成功。
- `windows-x86-mingw-wine`：交叉编译产物 `build/ci/kiri-windows-x86/blackengine.exe` 为 `PE32+ executable (console) x86-64, for MS Windows`；Wine 6.0.3 `wine64-stable` 执行输出 `kiri-wine-ok total = 45`（rc=0）。

### 云主机 VM（Ubuntu 22.04 x64，Kata sandbox）— 宿主权限阻塞（2026-12-20 复核）

可复现环境：`kiri 0.3.3`（缓存包 `/home/user/Projects/kiri/local-install/kiri_0.3.3_amd64.deb`，`sudo dpkg -i` 安装到 `/usr/bin/kiri`；亦可用 `/home/user/Projects/kiri/local-install/extracted/usr/bin/kiri`）、`docker 27.5.1`，`sudo -n` 可用。

- 模式确认：源码无 rootless / 免 cgroup 开关。Linux daemon 必须以 uid 0 运行；`crates/kiri-init/src/linux/mod.rs` 的 `cgroup2_root()` 只接受可写 cgroup2（`/sys/fs/cgroup` 或其它 rw cgroup2 挂载），否则尝试 `mount("cgroup2")`；`crates/kiri/src/guest.rs` 的 `linux_agent_data()` 在 Linux 直接用宿主 `/var/lib/kiri`（没有独立 Linux VM 后端，`kiri raw run` 也走同一 `kiri-init`）。
- 当前进程处于嵌套 user namespace + cgroup namespace（`/proc/self/uid_map` = `0 0 65536`，PID 1 = `0 0 4294967295`；cgroup ns inode 不同），`CapEff` 全量但无 init userns 权限：`mount -o remount,rw /sys/fs/cgroup`、`mount -t cgroup2 none <dir>`、`unshare -Ur -m` 内挂载均 `permission denied`；`/sys/fs/cgroup` 为 `ro,nosuid,nodev,noexec,relatime,nsdelegate,memory_recursiveprot`；无 `/dev/kvm`。`/sys/fs/cgroup/cgroup.controllers` 只读存在，`/sys/fs/cgroup/kiri` 不存在且无法 `mkdir`。
- 实际启动：`sudo -n kiri daemon` 可起 daemon；`sudo -n docker --context default run --rm ubuntu:22.04 uname -sm`：
  - 默认存储：`mount rootfs ... on /var/lib/kiri/containers/...` 报 `Invalid argument (os error 22)`（宿主 `/var/lib/kiri` 在 nested overlay 上）；
  - `sudo mount --bind /dev/shm/kiri-agent /var/lib/kiri` 换成 tmpfs 后 rootfs mount 通过，但 `kiri-init` 写 `/sys/fs/cgroup/kiri/<id>` 失败（目录无法创建），容器启动报 `kiri: run <id>: No such file or directory (os error 2)`；
  - `sudo -n kiri raw run ubuntu:22.04 uname -sm` 同样失败，并先报 `kiri-init: resource limits: error setting rlimit type 4: operation not permitted`、`write /proc/sys/net/ipv4/ip_forward: Read-only file system`、`netlink bind: Operation not permitted`，最后同一 cgroup `ENOENT`。
- 当前记录：`pwsh -NoProfile -File scripts/verify-kiri.ps1 -Scope All -AllowBlocked -OutFile build/ci/kiri-vm-recheck.json` 输出 `status=blocked`（`cgroup2: /sys/fs/cgroup mounted read-only ...` + `runtime-skipped`），不冒充通过；`-DryRun` 静态校验通过。Linux x86 容器真实验证仍以 Mac mini Kiri Linux VM 的记录为准，本轮不重复跑 BuildWorld。

## 跨平台 Windows 工具开发（macOS/Linux 宿主）

macOS/Linux 开发机不需要本机 Windows 编译器：`tools/cross-windows.ps1` 把任意 Wang 入口在 Kiri 的 `blackengine-kiri-windows:local` 容器内交叉编译为 `x86_64-pc-windows-msvc` PE，并可在同一镜像用 Wine 直接执行验证。

```powershell
# 任意入口（默认输出 build/cross-windows/<entry>/blackengine.exe）
pwsh -NoProfile -File tools/cross-windows.ps1 -Entry scripts/kiri/windows-smoke.wang -Run

# ASEprite 导入器 Windows 全链路回归
pwsh -NoProfile -File tools/test-aseprite-windows.ps1

# 引擎主入口交叉编译为 Windows PE 并用 Wine 跑 version
pwsh -NoProfile -File tools/cross-windows.ps1 -Entry src/main.wang -OutDir build/cross-windows/blackengine -Run -RunArgs version
```

- 自动发现 `kiri` 与 Linux x86_64 Wang CLI（`WANG_LINUX_EXE`、`build/wang-linux-x64`、`~/Projects/wang-bin/wang-linux-x64`，可显式 `-Kiri` / `-WangLinux` / `-Image`）。
- 编译参数固定 `TARGET_CC=x86_64-w64-mingw32-gcc`、`--target x86_64-pc-windows-msvc --no-plugins`；运行参数使用 `WINEDEBUG=-all WINEPREFIX=/tmp/wine WINEARCH=win64`，`-RunArgs` 只允许仓库内相对路径（挂载 `/work`）。
- 实测（2026-12-20 Mac mini）：`scripts/kiri/windows-smoke.wang` 交叉编译 731,225 B（0.70 MB）并 Wine 输出 `kiri-wine-ok total = 45`；`src/tools/AsepriteImport.wang` 813,194 B（0.78 MB）生成 86 B PNG，SHA-256 与 macOS native 一致，非法帧拒绝通过；引擎主入口 `src/main.wang` 交叉编译 962,198 B（0.92 MB）PE，Wine 运行输出 `blackengine 0.4.0-preview.1`。
- 本机 Windows 上的 `wang` 若处于旧 detached 分支缺 runtime 符号，可改用此 Kiri/Wine 交叉验证路径；宿主 Windows 真机回归仍适用于 `tools/test-mini-game.ps1` 等 PowerShell 链路。

## BuildWorld 集成

1. **流水线 stage**：`blackengine-common` 与 `blackengine-linux` 的 stage choices 已含 `kiri`（默认仍为 `gate`，不进入门禁）。`ci/blackengine-ci.ps1` 的 `kiri` 阶段调用 `scripts/verify-kiri.ps1 -Scope All -OutFile build/ci/kiri-verify.json`；`ci/buildworld/verify-buildworld.ps1` live 校验流水线定义。
2. **Kiri executor adapter（BuildWorld 仓 `neko233-com/buildworld`）**：`Step.Config` 设置 `executor: kiri` 时，BuildWorld 的 built-in executor 把 shell/pwsh/python 步骤包进 `docker --context kiri run --rm --platform linux/amd64`：
   - workspace bind mount 到 `/work`，步骤工作目录（`Config["working-directory"]`）映射为容器 workdir，越界目录直接拒绝；
   - `Config` 可覆盖 `context`（默认 env `KIRI_DOCKER_CONTEXT` 或 `kiri`）、`image`（默认 `ubuntu:22.04`）、`platform`（默认 `linux/amd64`）、`docker_exe`；
   - 环境变量只把变量名用 `-e NAME` 传入 docker CLI（值走进程环境），避免 secret 出现在 argv；重复 key 去重且步骤值后写覆盖。
   - 相关文件：`internal/engine/kiri.go`、`internal/engine/kiri_test.go`、`internal/engine/runner.go`；`go test ./internal/engine -count=1` 全量通过（48.55s）。

前提：Kiri 宿主要能启动容器（Linux 需可写 cgroup2；macOS/Windows 用 Kiri 自带 Linux VM）。
## 跨平台 Linux 工具开发（macOS/Windows 宿主）

`tools/cross-linux.ps1` 把任意 Wang 入口在 Kiri 的 Linux x86_64 镜像中交叉/本地编译为 `x86_64-unknown-linux-gnu` ELF，并可在同一容器直接运行；`ci/kiri/Dockerfile.linux-x86` 已包含 `gcc` 与 `libc6-dev`。

```powershell
# 任意入口（默认输出 build/cross-linux/<entry>/blackengine）
pwsh -NoProfile -File tools/cross-linux.ps1 -Entry src/main.wang -Run -RunArgs version
pwsh -NoProfile -File tools/cross-linux.ps1 -Entry scripts/kiri/windows-smoke.wang -Run

# Linux x86_64 交叉产物全套回归（smoke/main/Aseprite/Atlas/Texture）
pwsh -NoProfile -File tools/test-cross-linux.ps1
```

- 固定 `TARGET_CC=cc`、`--target x86_64-unknown-linux-gnu --no-plugins`，容器内赋予执行权限后运行；`-RunArgs` 只允许仓库内相对路径或普通参数。
- 实测（2026-12-20 Mac mini）：`scripts/kiri/windows-smoke.wang` 22,032 B（0.02 MB）输出 `kiri-wine-ok total = 45`；`src/main.wang` 283,256 B（0.27 MB）输出 `blackengine 0.4.0-preview.1`；`AsepriteImport.wang` 128,544 B（0.13 MB）生成 86 B PNG，SHA-256 与 macOS native / Windows Wine 一致；`AtlasBuild.wang` 210,144 B（0.20 MB）三个输出文件哈希与 macOS/Windows 一致；`TexturePack.wang` 161,016 B（0.15 MB）KTX 152 B、SHA-256 `e2ba2882…872a6c` 与其余平台一致。
- 一站式套件：`tools/test-cross-windows.ps1`（Windows PE + Wine：smoke/main/Aseprite/Atlas/Texture/glTF inspect/CheckConfig，Atlas 64×64 PNG 16,516 B，Texture KTX 152 B）与 `tools/test-cross-linux.ps1`（Linux ELF 同上）；`scripts/verify-kiri.ps1 -Scope Windows` 写入 `windows-x86-cross-suite`，`-Scope Linux` 写入 `linux-x86-agent-stage` 与 `linux-x86-cross-suite`。2026-12-20 Mac mini 两 scope 实测均 `status=passed`。glTF 套件包含外部 `.bin` glTF 与嵌 BIN 的 `.glb`（3 顶点/1 三角形、2 accessors/1 buffer），并校验坏文件拒绝；Windows PE 812,183 B（0.77 MB）、Linux ELF 143,824 B（0.14 MB）、macOS Mach-O 272,232 B（0.26 MB）三端输出一致。
- `tools/cross-windows.ps1` / `tools/cross-linux.ps1` 均支持 `-WorkingDir`（仓库内相对路径，映射到容器工作目录），用于 `TexturePack` 读取 cwd 下 `input.bgra`。
