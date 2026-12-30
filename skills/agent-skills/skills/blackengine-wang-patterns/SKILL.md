---
name: blackengine-wang-patterns
description: 编写 BlackEngine 与 Wang 源码的惯例：PascalCase 公共 API、@Version、严格所有权、定点与确定性、无全局可变状态、热路径零分配、显式错误、@Test 双端测试与命名规则。用于新增/重构 Wang 模块、修确定性或所有权错误、写测试。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine Wang 代码惯例

**Related skills:** `blackengine-testing`（验证流程）、`blackengine-code-review`（红线清单）、`blackengine-gameplay-frame`（玩法边界）。

BlackEngine 源码、测试与工具一律用 **Wang**（`*.wang`）。引擎内不得出现 C/C++/C#/Rust/Python 代码（第三方 vendored 包内的历史脚本除外，见其自带说明）。不引入托管运行时（无 CLR/JVM/Node 运行时）。

## 1. 模块与命名

```wang
import "../packages/wang-fixed/src/Lib.wang" as FixedMath;
@Version("1")

pub fn StartSpeed() -> int64 { return FixedMath.FromFloat(1.5); }
```

- 文件与测试用 PascalCase：`Physics2d.wang`、`SaveCodec.test.wang`。
- 公共函数 / 类型 / 字段 / 常量用 **PascalCase**（`Get-Wang` 时代的旧 snake_case API 只用于兼容既有导出，不新增）。
- 局部变量用小写驼峰命名。不可变绑定用 `const`，需要重新赋值时用 `var`。常量可在模块级声明，跨帧可变状态由实例持有。
- 注解的每一段都用 PascalCase，如 `@Version`、`@Test`、`@Editor.Button`。迁移时同步检查反射查询中的注解名。
- 受限公开面：`pub fn` / `pub class` 只导出真正需要跨模块使用的内容；内部 helper 不导出。
- 包命名：二方库 `wang-*`（如 `wang-json`），三方库 `*-wang`；官方引擎库目录用 `BlackEngine-<Name>`，包名小写。

## 2. 所有权与数据布局

- 严格遵守 Wang 所有权/借用检查；不要返回指向临时缓冲的切片/视图（`E_BORROW_ESCAPE`）。
- 跨调用复用的数据放在实例（`Session`、`State`、`World`）里；调用方读取实例字段，不复制整个数组。
- 帧接口 v2 的 `frame` / `sprites` 原位更新；下一次调用前读完本帧数据（详见 `blackengine-gameplay-frame`）。
- 容量有上限：对象池、事件队列、槽位、列表预先分配或显式限长；越界返回明确错误，不静默截断。
- 复合值用 `class`/`struct` 与显式构造函数；不要靠共享可变 JSON 树在子系统间传状态。

## 3. 确定性（模拟红线）

- 模拟是纯函数式推进：`(state, tick) -> new state`；`Step` / `Tick` 内**不读墙钟、不读随机源**。
- 权威数值用整数定点：Q16.16（`wang-fixed`）、Q20 等按模块文档；`float64` 只用于渲染插值或诊断。
- 浮点使用要限制在渲染/诊断层；需要跨 VM/native 逐位一致时用整数与 `FrameHash` 回归。
- 随机用显式种子与确定性 PRNG；按输入顺序排序，不依赖 Map 遍历顺序或语言默认排序做游戏规则。
- 固定步长（如 60 Hz）；输入在 tick 边界采样，回放与实时走同一入口。

## 4. 热路径与性能

- 每帧不新建大对象：复用缓冲、SoA 池、预分配数组；不要把 `List.New()` / `Map.New()` 放进逐帧循环。
- 引擎不使用 `gc.collect` 规避分配。
- 先测量再优化；性能改动必须给同环境前后数字（见 `blackengine-optimization`）。

## 5. 错误处理

- 后端不支持、依赖缺失、路径越界、解析失败必须**显式报错**（返回错误信封或 `Panic`/非零退出），禁止静默降级。
- CLI 统一输出单行 JSON，含 `schema` / `ok` / 错误字段；工具函数用 `{ ok, ... }` 信封而不是吞异常。
- 文件操作先做路径校验（拒绝 `..` 逃逸、绝对路径、符号链接非预期目标）；写入用原子写或先暂存后替换。
- 资源读取有大小上限；不把整文件无界读入。

## 6. 测试

```wang
@Test
fn FixedPointRoundTrip() {
    const a = FixedMath.FromFloat(1.5);
    AssertEq(FixedMath.ToFloat(a), 1.5);
    Assert(a > FixedMath.FromFloat(1.0));
}
```

```powershell
wang check src/YourFile.wang
wang test tests/YourFeature.test.wang -j 2
wang test tests/YourFeature.test.wang -j 2 --native
```

- 测试文件 `*.test.wang`，用例用 `@Test`，断言用 `Assert` / `AssertEq` / `Panic`。
- 新增或修改行为同时跑 **VM 与 `--native`**；报告数字必须来自实跑。
- 边界用例（空、越界、非法 UTF-8、链接、容量满）与正常路径一样重要。

## 7. 反模式

| 不要 | 改为 |
| --- | --- |
| 在 `Step` 里 `now_ms()`、`random()` 或读取环境变量 | 由调用方传入 tick 与种子 |
| 把 `float64` 存进权威状态并当作跨端一致依据 | 整数定点 + 仅在渲染时转换 |
| 逐帧 `List.New()` / `Map.New()` / 大数组拷贝 | 复用实例缓冲 / SoA 池 |
| 失败时返回默认值或走另一条后端 | 返回结构化错误；上层决定是否中止 |
| 新增 snake_case 公共导出 | PascalCase，旧导出保持兼容 |
| 把整个状态序列化后每帧 deep copy | 拆分字段、增量更新、按需快照 |

## 引擎文档

`AGENTS.md`、`docs/interface-lock.md`、`docs/frame-api.md`、`docs/physics-core.md`、`docs/physics2d.md`、`docs/physics3d.md`、`docs/audio-system.md`、`docs/ui.md`。
