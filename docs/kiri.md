# Kiri 容器验证（BuildWorld 可选阶段）

Kiri 是轻量容器引擎（Docker 替代），仓库为 [`libracoder/kiri`](https://github.com/libracoder/kiri)（v0.3.3，Apache-2.0；用户提到的 `neko233-com/kiri` 在 GitHub 不存在）。`AGENTS.md` 约定：Linux/Windows x86_64 经 Kiri（含 MinGW/Wine）跑通即按真机验证记账。

## 入口

```pwsh
# 探针 + 容器 smoke（严格模式：任何 blocked/failed 都 exit 1）
pwsh -NoProfile -File scripts/verify-kiri.ps1 -OutFile build/ci/kiri-verify.json

# 记录宿主能力缺口，仍 exit 0（只用于诚实记账，不代表验证通过）
pwsh -NoProfile -File scripts/verify-kiri.ps1 -AllowBlocked -OutFile build/ci/kiri-verify.json

# 经 CI dispatcher / BuildWorld（opt-in stage，不在 gate）
pwsh -NoProfile -File ci/blackengine-ci.ps1 plan -Stage kiri
pwsh -NoProfile -File ci/blackengine-ci.ps1 run  -Stage kiri
```

BuildWorld 的 `blackengine-common` 与 `blackengine-linux` 流水线已把 `kiri` 加入 stage choices（默认仍是 `gate`），不会自动进入门禁；`ci/buildworld/verify-buildworld.ps1` 仍校验全部流水线定义。

脚本步骤：`kiri --version`、`docker version`（direct 失败自动回退 `sudo -n`）、读取 `/proc/mounts` 检查 `/sys/fs/cgroup` 是否 `cgroup2 rw`、然后 `docker pull IMAGE` + `docker run --rm --platform linux/amd64 IMAGE uname -sm`，要求输出 `Linux x86_64`。结果 JSON 字段：`status`（`passed`/`blocked`/`failed`）、`checks`、`blockedReasons`、`failedReasons`、`versions`。

## 本机（Linux x64 沙箱 VM）实测与阻塞

环境：Ubuntu 22.04.5，Kata sandbox kernel 6.6.95.bck，根文件系统 overlay，`/sys/fs/cgroup` 只读挂载 `cgroup2 ro,...`，无 `/dev/kvm`。

已实跑：
- 下载 `kiri_0.3.3_amd64.deb` + SHA256 校验并安装；`kiri --version` = `kiri 0.3.3`，docker client/server = `27.5.1`。
- `sudo kiri host-access user`；无 systemd，手工启动 `sudo env KIRI_SOCKET_GROUP=kiri kiri daemon`，socket `/run/kiri/docker.sock` 就绪。
- 镜像拉取成功：`ubuntu:22.04`（29.9 MB，1 layer）；daemon image list 可见。
- 首次容器启动失败：`mount .../containers/<id>/rootfs: Invalid argument (os error 22)` —— 宿主根为 overlay，沙箱内核禁止 overlay-on-overlay；把 `/var/lib/kiri` 换成 tmpfs 后该步通过。
- 随后容器启动失败：`No such file or directory (os error 2)`，对应 Kiri 打开 `/sys/fs/cgroup/kiri/<id>` 失败：沙箱把 cgroup2 挂成只读，`mount -o remount,rw /sys/fs/cgroup` 与新建 cgroup2 挂载均 `permission denied`。
- `scripts/verify-kiri.ps1 -AllowBlocked` 实跑：`status=blocked`，`blockedReasons` 记录只读 cgroup2；报告 `build/ci/stage3-kiri-verify.json`。

结论：**本沙箱 VM 无法启动 Kiri 容器**，因此 Linux x86 容器阶段、Windows x86 MinGW+Wine 容器阶段均未验证，不能记为真机通过。Kiri 验证脚本/BuildWorld 阶段已接入，可在满足下列前提的宿主直接运行。

## Kiri 真实能力与前提

- Linux 宿主（root daemon）：直接用宿主内核跑容器，需要可写 cgroup2（通常在 systemd 主机正常）、root 权限、可用的 overlayfs 数据目录（数据目录不能在禁止嵌套 overlay 的只读/受限 overlay 上）。`docker --context kiri` 或默认 socket `/run/kiri/docker.sock`。
- macOS/Windows 宿主：Kiri 启动自己的 Linux VM；容器内跑 Linux x86_64 二进制。Windows x86 MinGW 交叉编译 + Wine 验证应在 Kiri 的 Linux 容器内准备 `mingw-w64` 与 `wine`/`wine64`，属容器流水线步骤，不是 Kiri 自带开关；当前未接入镜像构建。
- BuildWorld 真实任务：`buildworld-server-smoke` 在本机运行中，live 校验见 `ci/buildworld/verify-buildworld.ps1`；`kiri` 仅是 dispatcher 可选阶段，尚未在真实 Kiri 可运行宿主上跑过 BuildWorld 任务。