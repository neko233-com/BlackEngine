# 共享引用回归与 HUD 交替对照

2026-12-22，macOS Apple M4。两套工具链的 native 共享引用回归都失败。合批降低了主机绘制提交耗时，但三对整帧 P95 均上升。没有更换生产工具链、修改依赖锁或发布依赖。

## 工具链与实际依赖

| 项目 | 来源 |
| --- | --- |
| 正式 Wang | `../wang/target/release/wang`，1.0.0，17226416 字节，SHA-256 `03B13B7FCE14AA8DCB885F1DD7283398A343373BAD7E7C9A5BE1E27047709071` |
| 隔离 Wang | 同级工作区临时构建的 dev CLI，1.0.0，SHA-256 `E09A696EE785C08EBB9C2D67E231DC384DFB2B1C8EB16D782EE61AB97BAA292C`，只做功能检查 |
| 候选源码 | `../wang` 基于 `74f5f00d5e46012ade2df96aab114d8be3637f9b`，存在未提交更改。构建前后 1142 个输入文件清单摘要均为 `FB3D70A0302B7F3E5D09C7543C3B18CE46AD5BBED3893C02998B26EC93EDAEEC` |
| 两者共用 GUI | [wang-gui v0.3.3](https://github.com/neko233-com/wang-gui/tree/272c580254fddfc210600609ddd042a1499f6961)，commit `272c580254fddfc210600609ddd042a1499f6961`，tree `be3937ae779ffe615426cd3c3389a09fad81d023` |
| 实际缓存 | `build/wang-home/pkg/selector-v2-b0314a60211282bbb3a526ade8af5855caad12efa715d435183c73a539c9eadf`。缓存 HEAD 与锁和标签一致，143 个文件与 Git blob 一致，无额外更改。未消费同级 GUI 开发树。 |
| 项目锁 | `wang.lock` SHA-256 `0F785D80A5DF5C3DA6CB89658DA6F7295F4AF19E3A305BBEBEE179E30078C8F2` |

正式二进制无可验证的构建提交记录。内嵌 PNG 源与 blob `313b67bc252f76a98e58d4bfa2cc97c7836c90bd` 全文一致，不能据此推断整个编译器的提交。候选基于当时的本机工作树，用 Cargo 的 `build --locked --offline -p wang-cli --bin wang -j 2` 和独立目标目录生成，关闭 dev 调试符号和增量编译。源码摘要取 Git 索引及未忽略未跟踪的 Cargo.toml、Cargo.lock、crates 下实际存在文件，路径经 PowerShell 区分大小写排序去重，每行是大写 SHA-256、两个空格及相对路径，以 LF 连接后取 UTF-8 SHA-256。候选与正式构建有多处源码和配置差异。

## 共享引用

[最小回归](tests/SharedReference.test.wang) 仅依赖 Wang 内建类型。调用方保有原始强引用，向列表放入一个克隆，两项测试各自确认入表后强计数为 2。用弱引用观察计数，不额外持有强引用。回归源 SHA-256 为 `EA69E6312EE81D84B49DD048CBC5FF9043D2976E1570CA48638FAB21402026D8`。

| 检查 | 正式 | 隔离候选 |
| --- | --- | --- |
| 独立用例 wang check | 通过 | 通过 |
| VM 严格执行 | 2/2 | 2/2 |
| native 严格执行 | 0/2 | 0/2 |
| 读取列表元素后应有 2 个强引用 | 读值 7，强计数 1 | 读值 7，强计数 1 |
| 单独清空后应有 1 个强引用 | 长度 0，强计数 2 | 长度 0，强计数 2 |
| 玩家入口 wang check | 失败，12 条 | 失败，11 条 |

两次入口都检查 27 个模块。共有 3 条引擎共享引用与 8 条锁定 GUI 逃逸报告，正式入口另有 1 条内嵌 PNG 报告。最小用例证明当前不能直接用这个容器接管共享引用。运行时计数问题和现有借用诊断要分别验收。

在候选源码中，`crates/wang-aot/src/lib.rs` 的 List.Get 路径（5442–5452）从槽位取值，未给非移除式读取增加强引用，随后对调用结果执行临时接收者清理（4882–4885）。`crates/wang-aot/src/runtime_types.c` 的 wang_list_clear（334–341）只清长度和起始位。下一步先核对有类型的读取、入表转移和清空释放规则，区分读取与移除。先让这两项在候选 native 达到 2/2，再评估引擎 API 迁移。生产字段仍保持原有共享语义。

从引擎根目录运行下列命令。该模式不准备 GUI、不启动窗口，先执行单文件检查，然后用 VM 和 native 依次严格运行。当前 native 失败原样传给调用方。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode shared
```

单独复核真实玩家入口时，先按 README 准备缓存，再从引擎根目录运行。对照候选时只将本地变量 `$w` 指向隔离 CLI，不更改锁、缓存或用户的编译器选择。

```powershell
. ./scripts/guard.ps1
. ./tools/resolve-gui.ps1
$w = (Resolve-Path ../wang/target/release/wang).Path
$sample = (Resolve-Path ./examples/ChronoArena).Path
$oldHome = $env:WANG_HOME
try {
    $env:WANG_HOME = Join-Path $sample 'build/wang-home'
    [void](Get-BeGuiRoot -Editor $sample)
    Invoke-BeProcess $w @('check',(Join-Path $sample 'src/main.wang')) 50
} finally {
    $env:WANG_HOME = $oldHome
}
```

## HUD 交替对照

先按 [README](README.md) 准备锁定的 GUI。保持窗口前台。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode hud-ab
```

[HudAB](tests/HudAB.wang) 在一个 1280×720 OpenGL 窗口内顺序执行 AB、BA、AB。A 依次提交每个技能的文字和条形，B 先提交所有文字再合批条形，当前玩家默认 A，只有对照探针显式启用 B。只切换绘制顺序，不调整交换间隔，不插入读回或强制同步。每段预热完整 180 帧，再采 180 帧。沿用玩家的[回放输入](src/Replay.wang)，每帧两个 120 Hz 固定步，特效使用回放时标。预热和采样均核对 360 tick 及哈希 458928876。两组各 540 帧，采样期间文字缓存没有增长。固定步进不限定窗口实际帧率。

本机 Desktop 目录直接启动 PowerShell 受阻，实测使用受管的正式编译器直接执行 `build-bin tests/HudAB.wang --backend native --no-plugins`，将临时可执行文件的工作目录设为样例根目录。实际探针 SHA-256 为 `94425DEA21CB51ADD17A78A550C6213AB76DBE2BECEE6BF5A24AF2D78D8E8B08`。玩家 smoke 独立复核 6 张 PNG，均与原图逐字节相同。

| 顺序 | 整帧 P95 ms | P99 ms | 最长 ms | 绘制提交 P95 ms | present P95 ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| A1 | 11.141 | 11.273 | 11.350 | 5.604 | 5.971 |
| B2 | 12.203 | 12.383 | 12.405 | 4.003 | 8.283 |
| B3 | 12.237 | 12.346 | 12.479 | 4.052 | 8.308 |
| A4 | 11.163 | 11.291 | 22.337 | 5.251 | 5.957 |
| A5 | 11.127 | 11.827 | 12.868 | 5.279 | 5.919 |
| B6 | 12.183 | 12.308 | 12.360 | 3.984 | 8.297 |

下表按组汇总原始样本后计算分位数。空白表示没有直接测量。

| 指标，单位 ms | A P50 | A P95 | A P99 | A 最长 | B P50 | B P95 | B P99 | B 最长 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 相邻 present 返回 | 9.402 | 11.150 | 11.324 | 22.337 | 8.156 | 12.220 | 12.344 | 12.479 |
| 绘制提交 | 5.030 | 5.326 | 5.859 | 5.968 | 3.773 | 4.007 | 4.405 | 4.726 |
| 其中 HUD | 2.314 | 2.557 | 2.695 | 2.796 | 1.019 | 1.232 | 1.347 | 1.396 |
| present 主机调用 | 2.286 | 5.957 | 6.162 | 17.117 | 3.001 | 8.297 | 8.485 | 8.687 |
| 纯交换阻塞等待 | | | | | | | | |
| GPU 执行 | | | | | | | | |
| 物理显示间隔 | | | | | | | | |

绘制提交从调用 Renderer.Draw 前到 present 前，覆盖世界、后处理和 HUD 的主机耗时。两组每一帧进入 present 时仍有待提交的形状顶点，A 每帧 8–9 批、B 每帧 2–3 批。GUI v0.3.3 的 `src/gui.wang` 235–244 行和 `src/windows.wang` 432–468 行表明，present 包含最后一个形状批次、GL 错误检查和 AppKit flushBuffer。主机墙钟包含执行与可能的等待，不能单独归因于交换阻塞。P95 不能跨阶段相加。

直接运行时，超过 16.667 ms 的帧 A 有 1 帧，B 有 0 帧。

### 脚本入口复验

另在临时工作目录验证 `run.ps1 -Mode hud-ab`，脚本、项目清单与锁逐字复制，链接原源码、资产和已核验缓存。相同次序、预热及采样数，结果单列。三对整帧 P95 依次为 A1 11.137 / B2 12.132、B3 12.184 / A4 11.152、A5 11.132 / B6 12.190 ms。

| 每组 540 帧 | 整帧 P95 ms | P99 ms | 最长 ms | 绘制提交 P95 ms | present P95 ms | 超过 16.667 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| A | 11.141 | 12.788 | 22.652 | 5.510 | 5.965 | 2 |
| B | 12.184 | 12.350 | 21.283 | 4.073 | 8.252 | 1 |

两次运行中 B 的整帧 P95 都较高，P99 方向不一致，B 仍会遇到超过 20 ms 的长帧。短样本不足以证明整体提速、持续 120 Hz 或物理输入延迟。下一项是取得带提交与交换边界的受支持宿主计时，保持同样场景和节奏复验。

共用绘制路径改动后另跑原生 ChainProbe，12 轮共 48 次进程内合成动作通过，固定步溢出 0。该运行使用实时时钟，未合并到固定回放的 A/B 样本。
