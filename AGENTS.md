# AGENTS.md —— BlackEngine

纯 Wang 游戏引擎。core + editor 双模块。本文件只写会改变行为的事实。

## 命令（全部本地 PowerShell，无 CI、无 GitHub Actions）

```powershell
$be = ".\tools\be.ps1"

& $be status                    # 环境/能力面自检
& $be build                     # native AOT 构建 src\main.wang -> build\be
& $be test                      # 解释器套件 + native 套件
& $be render demo               # 跑产物（demo|editor|game|bench|shots）
& $be shots                     # 渲染参考帧到 build\shots
& $be pack                      # 出 dist\blackengine-<ver>-windows-x64.zip + SHA256SUMS
```

单文件调试：

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\main.wang
& $w run src\demo_cube.wang
& $w build-bin src\demo_cube.wang --backend native --no-plugins -o build\demo-cube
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