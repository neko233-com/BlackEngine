# 同步和增量验证

在仓库根目录用 pwsh 7.7+。每轮开工运行一次 `dev`。它要求 GitHub 仓库名严格匹配 `neko233-com/BlackEngine`、可见性为 `PUBLIC`、默认分支和本地分支均为 `main`。`origin` 的 fetch 与 push 各限一个相同的 `https://github.com/neko233-com/BlackEngine` 地址（可带 `.git`），只快进 main，然后检查当前工作树相对 HEAD 的本地引擎改动。已是最新或本地领先时保留未提交文件。需要快进但工作区有改动、历史分叉或远端核验失败时停止。无需验证时用 `sync`。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 dev
pwsh -NoProfile -File ./tools/be.ps1 impact src/core/ObjectPool.wang
pwsh -NoProfile -File ./tools/be.ps1 test object_pool frame_anim:frame_pool
pwsh -NoProfile -File ./tools/be.ps1 unit tab_strip:drag_scroll docktree:group_merge
```

## 选择 Wang 编译器

源码树中的命令通过 [Get-Wang](../scripts/guard.ps1) 选择同一份编译器。支持显式参数的入口先用本次的 `-Wang` 或 `-WangExe`，其次取 `WANG_EXE`，最后只找同级仓的 `../wang/target/release/wang`，Windows 使用 `wang.exe`。显式路径无效或缺少 Release 时直接报错。不会搜索 PATH、debug、其他工作区或历史的 `build/toolchain`。需要检查 C++ 导出能力的入口仍用 `-CppEmitter`，在同一份编译器上探测能力。

安装版按[随包清单](bootstrap.md)核验用户目录中的编译器与 GUI，外部参数和环境变量都不能替换它。校验失败时检查安装内容。开发版的 Release 路径本身不能证明源码版本，复现实验时请记录实际文件的 SHA-256。

在仓库根目录用以下命令核对选择结果。第一项在隔离目录用占位文件模拟选择与拒绝路径，不执行编译器。第二项只读取当前所选文件的路径和摘要。

```powershell
pwsh -NoProfile -File ./scripts/test-wang-resolver.ps1
pwsh -NoProfile -Command '. ./scripts/guard.ps1; Get-FileHash -LiteralPath (Get-Wang) -Algorithm SHA256'
```

编辑器主入口的严格所有权检查、Host 路径测试及对应的 Release 摘要见[编辑器验证记录](editor-production.md#编辑器入口与编译器)。

## 本地循环

按[增量验收顺序](../AGENTS.md#验证纪律)先选变化文件和相关用例。各车道并行做无窗口检查并共享结果。所有相关 Headless 通过后，主 Agent 才按需合并一次 HD 画面检查。输入未变时复用已有证据。纯文档无需启动玩家。下方各命令按需选用。

- `impact` 只列计划。省略路径时读取已暂存、未暂存和未跟踪的引擎 Wang 文件。可显式提供一组 `src/` 或 `tests/` 下的模块。静态分析沿带引号的相对 Wang 导入寻找依赖它们的测试。运行时文件、配置、编辑器、PM 和脚本要单独验证。
- `test auto` 执行同一计划。超过 8 个文件或有未覆盖的源文件时停止，改用明确的选择。没有相关改动时返回 `no_engine_changes`，代表未执行。只有对象池影响帧动画时，帧动画只测 `frame_pool`。同轮帧动画自身改变时保留整份测试。
- `test` 后跟引擎测试简称或 `tests/…test.wang` 路径。冒号后为函数名子串。每个文件只选一次，最多 16 个文件。空参数、未知文件、无匹配、退出异常、跳过或双端计数不同均不能通过。可用 `dev object_pool:late_callback` 合并同步和指定测试。
- `hot [-IncludeLive] [-IncludeSchema] [-Project P]` 运行 `tools/verify-hot-update.ps1` 本地签名热更全流程（默认 4 阶段；全量 7 阶段加 `-IncludeLive -IncludeSchema`，Linux x64 实测约 127s）。CI 侧对应 `hot` 阶段，设 `BE_HOT_FULL=1` 打开全量。
- `shader [verify|lint|sources|probe]` 走统一的 shader2d 入口（`tools/shader2d.ps1`），按主机平台选择锁定 wang-gui 宿主后端；`lint`/`sources` 不需要 GPU，`verify` 跑 10 VM + 10 native 单测、AOT diagnose 探针与 16 像素图集校验。详见 [2D Shader 调试与诊断](shader2d.md#调试与诊断)。
- `unit` 仅允许[已审查的编辑器无窗口单元](../editor/docs/headless.md)。UI 变更另选相关输入计划、截图或局部视觉验证。
- 无需每轮全量。测试只占一个守护槽，进程按序运行并共用总期限。引擎按测试导入复制依赖和非 Wang 夹具。常规测试共用一个守护进程，指定渲染基准的文件仍逐端核图。成功结果不缓存。JSON 的 `prepareMs` 和 `runMs` 分别记录准备、执行阶段，网络同步另计 `syncMs`。外层 shell 启动和收尾可能增加实际耗时。

## 提交和推送

检查本次差异、验证相关改动并提交后，在用户已授权时运行 `pwsh -NoProfile -File ./tools/be.ps1 push`。要求工作区干净。再次核验远端并同步，只推本地已提交的 main 到远端 main，再次核对两个 origin 地址，回读 GitHub 仓库名、默认分支、`PUBLIC` 可见性和提交 SHA。若网络中断，先回读远端再决定是否重试。

同步规则的离线测试见 `scripts/sync-main.test.ps1`。选例、依赖复制、基准图和空筛选的回归见 `scripts/test-focused.test.ps1`。

## 原生增量构建

`be build` 与 `scripts/build.ps1` 默认走内容寻址增量安全缓存，不再依赖 Kiri 或历史备份。编译器/源码/参数/依赖图任一变化才重编；命中前校验产物 SHA-256，损坏或陈旧条目自动重编，缓存有界（48 项 / 1 GiB）LRU 清理。`be build -Force` 强制重编，`-NoCache` 绕过缓存；细节与实测见 [原生本机构建与增量安全缓存](native-build.md)。
