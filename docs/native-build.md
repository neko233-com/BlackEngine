# 原生本机构建与增量安全缓存

Windows / macOS / Linux 三个宿主都在仓库当前目录用本机 Wang 编译器原生构建、运行和验收。默认路径不使用 Kiri 容器，不做历史备份；旧交叉脚本仅作可选的异平台预览工具。

## 入口

```powershell
pwsh -NoProfile -File ./scripts/build.ps1                 # 主入口，默认增量安全缓存
pwsh -NoProfile -File ./tools/be.ps1 build                # 同上；-Force 强制重编，-NoCache 绕过缓存
pwsh -NoProfile -File ./tools/be.ps1 build -Output build/be -Force
pwsh -NoProfile -File ./scripts/test-build-cache.ps1      # 缓存回归
```

`be build` 支持 `-Entry`、`-Output`（避免与 pwsh 通用参数 `-Out` 前缀冲突）、`-Quiet`、`-Force`、`-NoCache`、`-TimeoutSeconds`。

## 缓存安全模型

- **完整内容键**：编译器二进制 SHA-256、宿主/架构/运行时平台、root、入口、全部 `build-bin` 参数、相关环境变量（`TARGET_CC`/`CC`/`CFLAGS`/`WANG_TARGET`/`WANG_FEATURES`）、`wang.toml`/`wang.lock` 内容哈希，以及 `wang package-graph` 报告的全部本地模块内容哈希。
- **快速依赖索引**：首次构建把模块清单与哈希写入 `build/.be-build-cache/index/<base>.idx`（TSV，避免 PowerShell JSON 冷启动开销）。后续仍逐模块重算 SHA-256；只有全部一致才直接得到缓存键，否则重新跑 `wang package-graph` 生成新键。无源码变更时跳过 package-graph 子进程（实测键计算 167 ms → 83–87 ms，命中总耗时 185 ms → 98–102 ms）。
- **命中校验**：读取缓存可执行文件后重新计算 SHA-256 与字节数，与 manifest 不一致就丢弃并重编，不把损坏文件当缓存命中。
- **原子发布**：编译输出写到缓存根下的私有 `tmp-*` 目录，确认可执行文件非空并计算哈希后再写 manifest、原子移动到输出目录（同卷临时文件 + 覆盖移动）；Unix 产物显式设置可执行位。
- **并发互斥**：按 key 使用 `locks/<key>.lock` 跨进程互斥，等待者拿到锁后重新检查缓存；锁文件保留以免 Unix 上删除 inode 破坏互斥。
- **无历史备份与有界清理**：缓存只保留当前内容键产物，最多 48 项 / 1 GiB 的 LRU；清理陈旧 `tmp-*`、失效索引和 7 天前锁文件，不保存旧构建备份。

## 实测（Mac mini，2026-12-20）

| 场景 | 耗时 | 产物 |
|---|---:|---:|
| `scripts/build.ps1` 主入口冷编译 | 1,792 ms（compile 1,492 ms，key 260 ms） | 387,688 B（0.37 MB） |
| 同输入第二次构建（缓存命中） | 100–102 ms（key 78–87 ms，publish 8–15 ms） | 同上，SHA-256 校验复用 |
| `scripts/test-build-cache.ps1` 小工具冷编译 / 命中 | 1,208 ms / 71 ms（compile 999 ms / 0 ms） | 208,008 B（0.20 MB） |

`scripts/test-build-cache.ps1` 覆盖：首次 miss → 缓存命中、同 mtime 改源码仍失效、参数变化失效、缓存可执行文件单字节损坏自动重编并恢复原哈希、`-Force` 重编、`-NoCache` 绕过缓存、LRU 清理保留当前项并删除垃圾目录。

## 已接入工具

- `scripts/build.ps1`（主引擎）
- `tools/be.ps1 build`
- `tools/test-lz4-tool.ps1`、`tools/test-save-codec.ps1`
- `tools/text-asset.ps1`（OBJ/Tiled inspector）
- `tools/aseprite-import.ps1`、`tools/gltf-tool.ps1`、`scripts/bench.ps1`、`scripts/pack.ps1`、`scripts/preview.ps1`、`tools/be-cli.ps1 build`

其他直接 `build-bin` 的脚本可改为调用 `scripts/guard.ps1` 暴露的 `Invoke-BeBuildBin`：

```powershell
$r = Invoke-BeBuildBin -Wang (Get-Wang) -Entry (Join-Path $root 'src/tools/Tool.wang') `
    -OutDir (Join-Path $root 'build/tool') -ExtraArgs @('--backend','native','--no-plugins') -Root $root
```

返回对象含 `Cached`、`Exe`、`Key`、`ElapsedMs`、`KeyMs`、`CompileMs`、`PublishMs`、`Bytes`、`Sha256`、`Lines`。

## Linux 宿主实测（2026-12-20）

- 原生当前目录编译：冷编译 7.57 s；独立进程缓存命中 352–375 ms（key 256–278 ms + publish 66 ms），约 21x。
- 同进程回归命中 90 ms；`scripts/test-build-cache.ps1` 通过（firstMs 6785 / hitMs 90）。
- 缓存根默认 `<root>/build/.be-build-cache`；`Invoke-BeBuildBin -CacheRoot <dir>` 可隔离测试缓存。
- 共享缓存根时可用 `-CacheScope <platform-project>`（或环境变量 `BE_BUILD_CACHE_SCOPE`）追加一层隔离目录；合法字符 `[A-Za-z0-9._-]`，不同 scope 互不复用条目。

- `Invoke-BeBuildBin` 自动识别 `build-bin` 实际输出名（不再固定 `blackengine`），缓存清单记录 exe 名；新增 `-SlotWaitSeconds` 透传编译槽等待。
- 已接入更多验证脚本：`test-scene-matrix.ps1`、`test-shader2d.ps1`、`test-ui-presets.ps1`、`test-vfx-render.ps1`、`test-audio-monitor.ps1`、`test-asset-audit.ps1`。

- `Invoke-BeBuildBin -ArtifactName` 支持缓存非可执行构建产物（如 Windows `--mode app` 的 `game.obj`）；`tools/demo-player/build.ps1` 改用固定 stage + 项目内对象缓存。
