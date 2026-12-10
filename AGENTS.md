# AGENTS.md —— BlackEngine

纯 Wang 游戏引擎，对标 Unity 7 URP 的能力面。本文件只写会改变行为的事实。

## 命令

```powershell
wang check .
wang test . -j 4
wang run src\main.wang
wang build-bin src\main.wang --backend native --no-plugins -o build\be
```

## 硬约束

- 引擎代码 100% Wang。禁止引入 C/C++/C#/Rust 到仓库；宿主 API 只经 `extern` DLL import 调用。
- 不复制 Unity 概念：没有 `GameObject`/`MonoBehaviour`/`Component` 式 ECS 反射容器；实体是扁平结构体集合。
- 无 GC 假设：热路径禁止逐帧新建大对象；帧内分配走 arena，跨帧对象走显式池。
- 确定性：模拟是 `(state, dt)` 的纯函数；禁止在 `step_*` 里读墙钟或随机源。
- 渲染 pass 必须声明读写资源，禁止隐式全局状态机。
- 本仓库是独立 Git 仓库，作为 Wang 的 git tag 依赖被消费，**不得**成为 wang 主仓库的 submodule。

## 验证纪律

- 改 kernel 后必须跑 `wang test .`，并实跑 `wang run src\main.wang` 核对输出。
- 任何"已支持"的说法都要有可执行命令佐证；未实现的能力写 `planned`。

## Wang 语法要点（本项目踩过的坑）

- `let`/`var` 绑定；`val` 等同 `let`。
- 位运算符 `&`/`|` **不可用**（`&` 会被当成注释起手），掩码判断用取模或比较。
- `List.get` 的索引类型是 `int32`，用 `int64` 会类型不匹配。
- 没有 `match` 表达式，分支只用 `if`/`else if`。
- 字符串插值 `"{expr}"`；类字段以 `;` 结尾。
