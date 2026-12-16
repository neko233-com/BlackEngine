# AGENTS.md —— BlackEngine

纯 Wang 游戏引擎。core + editor 双模块。本文件只写会改变行为的事实。

## 仓库与进程

- 只使用私有仓库。主分支固定为 `main`，推送前核对远端为私有并回读默认分支。
- Windows 开发入口用 pwsh 7.7+。启动 Wang/warm、测试和编辑器时使用 `scripts/guard.ps1` 的 `Invoke-BeProcess`，指定期限，不按进程名批量终止。
- 仅清理本工作区有归属标记且已释放的临时目录。场景、用户素材和其他版本的发布包不得当作缓存清除。

## Shell 规范（2026-12-11）

- 所有命令、脚本、文档一律使用 **pwsh（PowerShell 7）**，不使用 Windows PowerShell 5.1 的 `powershell.exe`。
- 本机已实测 `pwsh 7.7.1`；缺失时安装：`winget install --id Microsoft.PowerShell --source winget`。
- 调用脚本统一用 `pwsh -NoProfile -File ./path/script.ps1`；内联命令用 `pwsh -NoProfile -Command "..."`。

## 命令（全部本地 PowerShell，无 CI、无 GitHub Actions）

```powershell
$be = ".\tools\be.ps1"

& $be studio                    # Windows 交互式编辑器，F1 编辑器，F2 后台
& $be studio shots              # 两种模板和 Lighting 关键帧
& $be studio smoke              # 隐藏窗口，切换，呈现，关闭
& $be maintain                  # 清理已过期的闲置工作目录
& $be status                    # 环境/能力面自检
& $be build                     # native AOT 构建 src\main.wang -> build\be
& $be test                      # 解释器套件 + native 套件
& $be render demo               # 跑产物（demo|editor|game|bench|shots）
& $be shots                     # 渲染参考帧到 build\shots
& $be pack                      # 出 dist\blackengine-<ver>-windows-x64.zip + SHA256SUMS
```

单文件调试：

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
Invoke-BeProcess $w @('check','src/main.wang') 60
Invoke-BeProcess $w @('run','src/demo_cube.wang') 120
Invoke-BeProcess $w @('build-bin','src/demo_cube.wang','--backend','native','--no-plugins','-o','build/demo-cube') 300
```

## 硬约束

- 引擎代码 100% Wang（`*.wang`）。仓库内禁止 C/C++/C#/Rust/go.mod。
- 接口冻结：`docs/interface-lock.md` 是并行车道的公共契约。改签名必须同一次改动里更新它。
- 每帧不要新建大对象：帧内缓冲预分配，图像/场景对象跨帧复用。
- 模拟是 `(state, dt)` 纯函数：禁止在 `step_*` 里读墙钟或随机源（确定性 `frame_hash` 是验收项）。
- 后端不支持必须显式报错，禁止静默降级（`platform: backend "x" not available in this build: ...`）。
- 本仓库是独立 Git 仓库，被 Wang 以 `git + tag` 依赖消费，**不得**做 wang 主仓库的 submodule。

## Wang 语法雷区（实测，踩过的）

- 无 `const` → 顶层 `let NAME: T = ...;`
- 无位运算 `^ & | << >>` → 用 `%` `/` `*` 或 `core/png.wang` 的 `xor32`
- 无 `match` / `enum` / `trait` / `null`
- `(expr) as T` 不允许 → 先 `let n = ...; let i = n as int32;`
- List 索引 `int32`：`list.Get(i as int32)`；构造 `List.New()`；追加 `push`（无 `add`）
- `string` 无 `byte_at`；字符串字面量内不能转义引号 → 先绑局部变量
- 方法无接收者参数，`self` 隐式
- `@version("1")` 必须在全部 `import` 之后
- 相对导入按**当前文件目录**解析：`src/core/x.wang` 里写 `import "png.wang" as png;`
- **AOT 不支持顶层 `var` 全局**；`let` 全局持有的可变对象/List 不跨调用持久化 → 状态用局部变量+参数传递，不要全局单例（踩过：全局 XOR 表 lazy 初始化在 native 下每次重建，640×360 PNG 直接挂死）

## 物理与模拟架构规范（2026-12-11）

- **定点优先**：物理权威状态（位置/速度/质量/惯性/碰撞流形/求解器）一律用 int64 定点（Q 格式）。float64 只允许出现在渲染插值、UI 显示或一次性诊断，不得参与模拟决策。禁止浮点取模等 AOT 不支持的运算。
- **tick 是唯一时间源**：模拟入口统一为 `Step(world, dt_ticks)` 纯函数，固定步长；不读墙钟、不读随机源。同一初始状态 + 同一 tick 序列必须得到同一 `frame_hash`。
- **网络三态**：从设计上同时支持帧同步（输入重放）、状态同步（快照 + 插值）与单机（帧同步的特例）。所有候选对、接触流形、事件队列必须按稳定 id/注册序排序；禁止依赖哈希遍历顺序。
- **可插拔 broadphase**：空间索引（四叉/八叉/SAP/BVH）必须作为可替换组件，候选对输出稳定且可与暴力 O(n²) 基线对照；对象规模增长靠显式 scratch 复用，不靠帧内大分配。
- **Editor 无运行预览**：不启动游戏也要能对物理世界 step / 回滚 / 画到 image.Image，让非程序人员用 PNG 与 frame_hash 做视觉验收。每个物理模块必须提供 tick 级 replay 测试与解释器/native 双端一致的 frame_hash。
- **0 GC 口径**：无顶层 `var` 全局；世界、求解器、索引、事件队列全部显式传参。循环引用是设计内泄漏，不允许把 `gc.collect` 作为解决方案。

## 帧率解耦与 NetSync 规范（2026-12-11）

- **渲染与物理必须解耦**：物理/服务端/回放走固定 tick；渲染跟随刷新率（60/120/144/240 Hz、可变、VSync、降分辨率）。渲染侧用 accumulator + alpha 在相邻物理快照间插值，禁止把可变帧 dt 喂进物理 Step。
- **按语义选 dt**：动画/UI/叙事/Tween/相机/脚本允许可变 dt；粒子/布料/流体/柔体可自适应步长（误差大切小步）；竞技同步/回放/服务端/单机物理必须固定 tick。混用时在类型或 API 名上区分 `dt_ticks` 与 `dt_seconds`，不得隐式转换。
- **NetSync 是一等可选库**：从设计上同时支持输入重放（帧同步）、状态快照 + 插值（状态同步）与单机；传输层抽象（loopback / 本机双实例 / 真实 socket）可替换，业务代码只依赖 tick、输入序列与 frame_hash。接入网络不得要求改玩法模拟代码。
- **编辑器双实例自检**：一台电脑可开两个 editor 实例做本机联机验证（server/client 或双 client + 本机 server），必须能用命令与截图证明两侧 tick/快照一致；这是 NetSync 的验收方式，不是可选项。

## 性能事实（本机 debug 构建实测，2026-12-10）

| 项目 | 数字 |
|---|---|
| native AOT 简单操作 | ~300 M ops/s |
| 解释器 | ~0.33 M ops/s（约 900× 慢，测试必须小规模） |
| `image.plot` | ~46 M px/s（640×360 一遍 5 ms） |
| PNG 编码 640×360 | 561 ms（stored DEFLATE，无压缩） |
| 3D 场景 640×360 | 39 ms/帧（32 三角、阴影 pass、53060 像素） |

→ 静帧用 640×360，动画用 320×180。PNG 只给关键帧落盘。

## 验证纪律

- 改任何模块后：`& $be test`（解释器 + native 双套件）。
- 出图类改动必须落 PNG，并确认像素非全黑（`image.frame_hash` 或肉眼看图）。
- 任何"已支持"都要有可执行命令佐证；没跑过的写 `未验证`，缺能力的写 `[blocked] 原因`。

## 并行多 agent 开发

- 默认按并行车道推进：能拆成互相独立的任务就拆，尽量同时开多个子 agent（默认上限 30 个，以当前 harness 实际可开的数量为准）。
- 每个车道遵守“一文件一写者”：子 agent 只写自己车道拥有的文件；docs/interface-lock.md 是公共契约，改签名必须同一次改动里更新它。
- 子 agent 不提交、不 checkout/reset/clean；由整合者（主 agent）验证、合并、分阶段 commit/tag/push，并做远端回读确认。
- 每条车道必须自带验证证据（命令输出、测试数字或落盘 PNG）；没有证据的“已完成”不算完成。
- 车道之间如有依赖，先按依赖顺序排队，其余车道继续并行，不允许空等。