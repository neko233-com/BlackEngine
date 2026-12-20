# Kiri 容器验证（Linux x86 + Windows x86 MinGW/Wine）

Kiri 是轻量容器引擎（Docker 替代），仓库为 [`libracoder/kiri`](https://github.com/libracoder/kiri)（v0.3.3，Apache-2.0；`neko233-com/kiri` 不存在）。`AGENTS.md` 约定：Linux/Windows x86_64 经 Kiri 容器（含 MinGW/Wine）跑通即按真机验证记账。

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

### 云主机 VM（Ubuntu 22.04 x64，Kata sandbox）— 宿主权限阻塞

- `/sys/fs/cgroup` 为 `cgroup2 ro,...`；`mount -o remount,rw` 与新建 cgroup2 挂载均 `permission denied`；无 `/dev/kvm`。
- 宿主根为 overlay，Kiri 首次 `mount rootfs` 报 `Invalid argument (os error 22)`；临时把数据目录换 tmpfs 后仍需写 `/sys/fs/cgroup/kiri/<id>`，容器启动报 `No such file or directory (os error 2)`。
- 因此 VM 上 `verify-kiri.ps1 -Scope All` 输出 `status=blocked`（记录 `cgroup2` 只读等），exit 1；严格不记为通过。VM 仍可执行 `-DryRun` 静态校验与 `ci/test-ci.ps1` 全量断言。

## BuildWorld 集成

1. **流水线 stage**：`blackengine-common` 与 `blackengine-linux` 的 stage choices 已含 `kiri`（默认仍为 `gate`，不进入门禁）。`ci/blackengine-ci.ps1` 的 `kiri` 阶段调用 `scripts/verify-kiri.ps1 -Scope All -OutFile build/ci/kiri-verify.json`；`ci/buildworld/verify-buildworld.ps1` live 校验流水线定义。
2. **Kiri executor adapter（BuildWorld 仓 `neko233-com/buildworld`）**：`Step.Config` 设置 `executor: kiri` 时，BuildWorld 的 built-in executor 把 shell/pwsh/python 步骤包进 `docker --context kiri run --rm --platform linux/amd64`：
   - workspace bind mount 到 `/work`，步骤工作目录（`Config["working-directory"]`）映射为容器 workdir，越界目录直接拒绝；
   - `Config` 可覆盖 `context`（默认 env `KIRI_DOCKER_CONTEXT` 或 `kiri`）、`image`（默认 `ubuntu:22.04`）、`platform`（默认 `linux/amd64`）、`docker_exe`；
   - 环境变量只把变量名用 `-e NAME` 传入 docker CLI（值走进程环境），避免 secret 出现在 argv；重复 key 去重且步骤值后写覆盖。
   - 相关文件：`internal/engine/kiri.go`、`internal/engine/kiri_test.go`、`internal/engine/runner.go`；`go test ./internal/engine -count=1` 全量通过（48.55s）。

前提：Kiri 宿主要能启动容器（Linux 需可写 cgroup2；macOS/Windows 用 Kiri 自带 Linux VM）。