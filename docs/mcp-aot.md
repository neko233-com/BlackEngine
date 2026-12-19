# MCP stdio server × native AOT：`Io.ReadLine` 阻塞记录

## 1. 现象

`McpServer.wang` 是 NDJSON stdio 服务，循环里用 `Io.ReadLine()` 取一行请求。VM（解释器）可跑；native AOT（Cranelift）在构建期直接失败：

```bash
WANG=/home/user/Projects/wang/target/release/wang   # 修复前 release 1.0.0
"$WANG" build-bin src/McpServer.wang --no-plugins -o build/aot-mcp
```

```text
native AOT backend failed: AOT does not support builtin `Io.ReadLine` yet
  hint: use `--backend vm` only if you want an interpreter bundle
```

最小复现（不依赖引擎源码）：`tests/McpReadLine.repro.wang`

```bash
"$WANG" build-bin tests/McpReadLine.repro.wang --no-plugins -o build/aot-repro
```

## 2. 根因定位（上游 `../wang`）

| 层 | 文件 / 位置 | 现状（修复前） |
|---|---|---|
| AOT 分派 | `crates/wang-aot/src/lib.rs`，`builtin_call` 内建分派 | 只显式分派 `Io.Println` / `Io.Print`；`Io.ReadLine` 落入 `_ => (false, false)`，返回 `AOT does not support builtin ... yet` |
| AOT 运行时 | `crates/wang-aot/src/runtime_types.c` / `runtime.c` | 无 stdin 读取 C 原语；`Runtime` 结构体与 `declare(...)` 表也没有 read_line 槽位 |
| VM 对照 | `crates/wang-core/src/builtins.rs`（`"Io.ReadLine"` 分支） | `vm.host().read_line().unwrap_or_default()` |
| VM 宿主 | `crates/wang-core/src/host.rs` `StdHost::read_line` | `stdin().read_line(...)`；`Ok(0)` / 错误 → `None` → 空串；剥尾部 `\r`/`\n` |
| 类型/效应 | `crates/wang-core/src/checker.rs`（`Io.ReadLine` 签名：0 参 → `string`）、`crates/wang-core/src/interp.rs`（IO 效应清单） | 内建签名与效应声明早已存在，缺的只是 AOT 分派与 stdin 原语 |

纯 Wang 替代路径此前均不可用：`Io.ReadBytes` AOT 未分派；`Fs.open_reader("/dev/stdin")` 被沙箱 containment 拒绝；内建无 fd=0 读取入口。

## 3. 上游修复（已落地在 `../wang` main 工作树）

- `runtime_types.c`：新增 `wang_read_line()` —— POSIX `getline`，hosted Win64 `fgets`；剥尾部 `\r`/`\n`；EOF/读错返回空串，语义对齐解释器宿主；freestanding PE 未绑 stdin，返回空串桩。
- `lib.rs`：`Runtime` 增加 `read_line` 槽位，`declare("wang_read_line", &[], &[ptr])`，`builtin_call` 增加 `Io.ReadLine` 分派臂。
- `native_case_tests.rs`：新增 IR 分派单测 `io_read_line_lowers_to_stdin_runtime_import`（断言导入 `wang_read_line`）。
- `docs/aot-cranelift.md`：内建支持面补记 `Io.ReadLine` 与 freestanding 空串桩口径。

## 4. 实测记录（Linux x86_64，本机）

工具链：`/home/user/Projects/wang/target/debug/wang`（由本工作树 `cargo build -p wang-cli` 重建；`target/release/wang` 仍是旧 1.0.0，未重打 release）。

```bash
# 最小用例
wang build-bin tests/McpReadLine.repro.wang --no-plugins -o build/aot-repro-fixture
# → wang-aot: wrote build/aot-repro-fixture/blackengine (1 module(s), plugins off)
printf 'fixture line\n' | ./build/aot-repro-fixture/blackengine
# → fixture line

# 真实 MCP 入口
wang build-bin src/McpServer.wang --no-plugins -o build/aot-mcp
# → wang-aot: wrote build/aot-mcp/blackengine (35 module(s), plugins off)
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize"}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  | ./build/aot-mcp/blackengine
# → id=1 initialize 回包；id=2 tools/list 返回 17 个编辑器工具
```

Rust 侧：`cargo test -p wang-aot --lib -j 2` → 148 passed, 0 failed（含新增分派单测）。

行为对照：普通行原样回显；CRLF 尾部 `\r\n` 被剥；stdin EOF 返回空串（进程退出码 0）。

## 5. 未验证 / 剩余限制

- Windows MSVC、macOS、ARM native 本仓未复跑；Win64 走 `fgets` 64 KiB 静态缓冲，超长行会截断（POSIX `getline` 自适应扩容）。
- freestanding PE 构建未绑 stdin，`wang_read_line` 为空串桩，不读控制台。
- `Io.ReadBytes` / `Io.WriteBytes` 在 AOT 侧仍未分派，本修复不覆盖。
- stdin 并发读取、非阻塞 stdin、超时未测；`McpServer` 阻塞在 `ReadLine`，生命周期仍由宿主负责。
- 解释器/原生 stdout 逐字节一致性按门禁在完整标准库套件上复核；本轮只跑了受影响的 wang-aot lib 测试与上述两个 `build-bin` 实跑。
