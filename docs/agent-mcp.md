# Agent 接口：MCP 工具面 + CLI + skills

实现：`src/tools/McpRegistry.wang`（协议/注册表）、`src/tools/McpTransport.wang`（NDJSON 会话与分块行缓冲）、`src/editor/EditorMcp.wang`（编辑器工具与执行器）、`src/agent/ContextPack.wang`（确定性上下文包）、`src/AgentCli.wang`（命令行适配器）。状态口径见 `docs/unity-parity.md`。

## 1. 为什么是注册表而不是内置 server

- 引擎拥有**工具面**；传输（stdio / HTTP / SSE）由宿主或外部进程决定，不应绑死在引擎里。
- Wang 没有函数指针，但有 `interface` 动态派发：工具执行统一走 `ToolExecutor.execute(name, args)`，编辑器实现并保留自己的强类型 `EditorState`。
- 注册表是纯数据，可序列化、可热重载、可测试；协议层不读墙钟、不读随机源。

## 2. 协议

JSON-RPC 2.0 信封，已实现方法：

| 方法 | 行为 |
|---|---|
| `initialize` | 返回 `protocolVersion`、`capabilities.tools`、`serverInfo{name:blackengine,version}` |
| `ping` | 空 result |
| `tools/list` | 按注册顺序返回 `name/title/description/inputSchema` |
| `tools/call` | 校验工具存在后交给执行器；未知工具 -32602，不进执行器 |
| `resources/list` | 注册的资源 uri/name/description/mimeType |
| `resources/read` | 经 `ResourceReader` 读取实时内容；未知 uri -32602 |

协议层信封校验（`McpHandleWith`，不进执行器）：

- 请求顶层必须是 JSON 对象；数组（JSON-RPC 批请求）回 -32600。
- 若带 `jsonrpc` 字段，必须是字符串 `"2.0"`，否则 -32600。
- `method` 必须是字符串，否则 -32600。
- `params` 若存在必须是对象（或 null），否则 -32602。
- `tools/call` 的 `arguments` 若存在必须是对象，否则 -32602，不计入 `calls`。

错误码：-32600 非法请求、-32601 方法不存在、-32602 参数/工具名错误、-32700 解析错误。

## 3. 编辑器工具

| 工具 | 参数 | 作用 |
|---|---|---|
| `editor.scene.list` | — | 全部实体 id/name/visible/position |
| `editor.stats` | — | 选中、模式、实体数、组件统计、gizmo 模式 |
| `editor.entity.get` | `id:int` | 单个实体完整 transform/material |
| `editor.select` | `id:int` | 选中（真实修改编辑器状态） |
| `editor.move` | `dx,dy,dz:number` | 移动选中实体（编辑器吸附生效） |
| `editor.entity.add` | — | 添加 Cube 并选中（可撤销） |
| `editor.entity.delete` | `id:int` | 按 id 删除实体（可撤销） |
| `editor.entity.duplicate` | — | 复制选中实体并选中副本 |
| `editor.color.set` | `r,g,b:int` | 设置选中实体 albedo |
| `editor.play.toggle` | — | 进入/退出 Play 模式（退出恢复基线） |
| `editor.gizmo.set` | `mode:string` | 切换 gizmo：translate/rotate/scale |
| `editor.save` | `path:string` | 保存当前场景文档 |
| `editor.undo` | — | 撤销最近一条记录的编辑器动作（返回 `undone`） |
| `editor.redo` | — | 重做最近被撤销的动作（返回 `redone`） |
| `editor.snap.toggle` | — | 切换网格吸附；返回新的 `snap` 状态与 `step` |
| `editor.step` | — | Play 模式下一帧步进；Edit 模式下无动作 |
| `editor.load` | `path:string` | 从文件加载场景文档（清空历史） |

共 17 个工具。

## 4. stdio transport

`src/tools/McpTransport.wang` + `src/McpServer.wang`：

- NDJSON：一行一个 JSON-RPC 请求，一行一个响应。
- `McpSession` 与传输无关：`session_handle(line) -> line` 可直接接 stdin/stdout、socket 或测试字符串。
- 通知（无 `id`，如 `notifications/initialized`）不产生响应；空行在会话层忽略。
- 非 JSON 对象行返回 -32700；以 `[` 开头的批数组行返回 -32600；两类都计入会话 `malformed` 计数。
- 会话计数：`served`（已派发请求）、`notifications`（通知条数）、`malformed`（解析/类型拒绝条数）。
- `LineBuffer`（`McpTransport.wang`）是与传输无关的分块行缓冲：`PushChunk` 喂原始 stdin/socket 块，返回已完成行；`Flush` 在 EOF 取走末尾未闭合行。纯字符串状态，无时钟/IO，可单测。
- 大括号内语法错误的 JSON 会直接报错（Wang 无 try/catch，已文档化）。
- 资源：`resource_register` 注册元数据，`resources/list` 返回；`resources/read` 经 `ResourceReader` 返回实时内容。

实跑（真实进程管道，Linux x64 / bash；PowerShell 把 `/` 换 `\`、管道换成 `Get-Content ... |`）：

```bash
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize"}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  '{"jsonrpc":"2.0","id":3,"method":"resources/list"}' \
  | "$WANG_EXE" run src/McpServer.wang
```

```text
{"id":1,...,"result":{"capabilities":{"resources":{},"tools":{}},"protocolVersion":"2025-06-18","serverInfo":{"name":"blackengine","version":"0.3.0"}}}
{"id":2,...,"result":{"tools":[...12 tools...]}}
{"id":3,...,"result":{"resources":[{"uri":"blackengine://scene",...},{"uri":"blackengine://editor/stats",...}]}}
```

CRLF 行尾（`\r\n`）可被逐行裁剪，响应中不带残留 `\r`（有 `tests/McpTransport.test.wang` 回归）。

## 5. CLI

`$WANG_EXE` 指向 wang 编译器；`run` 之后用 `--` 分隔传给程序的参数。

```bash
"$WANG_EXE" run src/AgentCli.wang -- tools
"$WANG_EXE" run src/AgentCli.wang -- stats
"$WANG_EXE" run src/AgentCli.wang -- call editor.scene.list
"$WANG_EXE" run src/AgentCli.wang -- json '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
"$WANG_EXE" run src/AgentCli.wang -- pack        # 上下文包 JSON
"$WANG_EXE" run src/AgentCli.wang -- pack text   # 上下文包纯文本渲染
```

实测输出（节选，Linux x64）：

```text
call editor.stats -> {"id":1,"jsonrpc":"2.0","result":{"entities":4,"gizmo":"translate","mode":"edit","ok":true,"selected":-1,...}}
stats -> tools=17 calls=0 rejected=0
```

输出是单行 `Json.Stringify`（键排序），因此可逐字节断言；`pack text` 与 usage 行为纯文本。`call <tool> [json-args]` 的参数 JSON 由宿主 shell 负责引号转义；非法 JSON 在 Wang 内无 try/catch，进程直接终止（见第 8 节边界）。CLI 纯入口 `CliRun(args) -> string` 可被测试直接调用，`main` 只负责打印。

## 6. 上下文包（ContextPack）

`src/agent/ContextPack.wang`：把工具面 + 编辑器现场拍成一个确定性快照，agent 一次读取即可拿到上下文，不必逐个探测 tools/resources。

- `PackNew(registry)`：仅工具面（server、protocolVersion、tools、resources，editor 为 null）。
- `PackWithEditor(registry, state)`：叠加编辑器摘要（mode/selected/snap/snapStep/gizmo + 每实体 id/name/visible/position）。
- `PackText(pack)`：同一快照的纯文本渲染，可直接嵌入 prompt/控制台。

确定性约束：不读墙钟、不读随机源、不做文件 IO；同一 registry/state 两次构建字节一致，顺序即注册顺序。VM/native 均可测（`tests/ContextPack.test.wang`）。

## 7. Skills

- 项目级 OpenCode skills 在 `.opencode/skills/`（caveman 系列），配置在 `opencode.json`；见仓库根目录说明。
- 引擎侧 skill 语义 = 工具 + 文档 + CLI 的组合，不引入第二套运行时。

## 8. 验收

| 项 | 状态 | 证据（Linux x64，wang 1.0.0） |
|---|---|---|
| 注册/去重/注销/顺序 | done | `tests/McpRegistry.test.wang` 14/14 |
| initialize / ping / tools.list / tools.call | done | 同上 |
| 信封校验：顶层对象 / jsonrpc 2.0 / method 字符串 / params 对象 / arguments 对象 | done | 同上（数组顶层、数字 method、数组 params、数组 arguments、坏 jsonrpc 用例） |
| -32600 缺方法、-32601 未知方法、-32602 未知工具/缺参、不进执行器 | done | 同上（含缺 `method`、缺 `uri`、缺工具名用例） |
| 编辑器 17 工具 + 真实状态修改 | done | `tests/EditorMcp.test.wang` 6/6（VM + native），含 undo/redo/snap/step/load 分支 |
| CLI 适配器 | done | `tools` / `stats` / `call` / `json` / `pack` / `pack text` / usage；`tests/AgentCli.test.wang` 7/7（VM + native）+ 独立 native AOT 二进制实跑 |
| 上下文包（ContextPack） | done | `tests/ContextPack.test.wang` 4/4（VM + native），两次构建字节一致 |
| 解释器（VM）+ native AOT 测试后端 | done | 五个测试文件 `wang test --strict --quiet` 与 `--native` 均通过，0 unsupported |
| NDJSON stdio transport（真实进程管道） | done | `tests/McpTransport.test.wang` 7/7；`wang run src/McpServer.wang` 管道多请求多响应，通知不回包；`LineBuffer` 分块/Flush 用例 |
| CRLF 行尾裁剪 | done | `tests/McpTransport.test.wang` CRLF 回归用例，响应无残留 `\r` |
| resources/list | done | 2 个资源，stdio 实跑返回 |
| resources/read（实时内容） | done | `editor_mcp` scene 资源返回实时 YAML；registry/transport 用例覆盖 |
| MCP prompts / sampling | planned | 本轮只做 tools + resources |
| 鉴权 / 沙箱授权 | planned | 由宿主与 `platform` 能力层负责 |

### 8.1 Linux x64 实测记录

环境：Linux x86_64，`WANG_EXE=/home/user/Projects/wang/target/release/wang`（wang 1.0.0），`DISPLAY=:99.0`，PATH 含 `/home/user/tools/pwsh`。

```bash
# VM（解释器）
"$WANG_EXE" test tests/McpRegistry.test.wang --strict --quiet -j 4    # 14 passed
"$WANG_EXE" test tests/McpTransport.test.wang --strict --quiet -j 4   # 7 passed
"$WANG_EXE" test tests/EditorMcp.test.wang --strict --quiet -j 4     # 6 passed
"$WANG_EXE" test tests/ContextPack.test.wang --strict --quiet -j 4   # 4 passed
"$WANG_EXE" test tests/AgentCli.test.wang --strict --quiet -j 4       # 7 passed

# native AOT（Cranelift 原生测试二进制）
"$WANG_EXE" test tests/McpRegistry.test.wang --strict --quiet -j 4 --native   # 14 passed, 0 unsupported
"$WANG_EXE" test tests/McpTransport.test.wang --strict --quiet -j 4 --native # 7 passed, 0 unsupported
"$WANG_EXE" test tests/EditorMcp.test.wang --strict --quiet -j 4 --native    # 6 passed, 0 unsupported
"$WANG_EXE" test tests/ContextPack.test.wang --strict --quiet -j 4 --native  # 4 passed, 0 unsupported
"$WANG_EXE" test tests/AgentCli.test.wang --strict --quiet -j 4 --native      # 7 passed, 0 unsupported

# 独立 AOT 入口（build-bin，--no-plugins）
"$WANG_EXE" build-bin src/AgentCli.wang -o build/aot-cli --no-plugins   # 构建成功（36 modules）
./build/aot-cli/blackengine stats            # tools=17 calls=0 rejected=0
./build/aot-cli/blackengine call editor.stats
./build/aot-cli/blackengine pack text | head -6
```

真实 stdio 管道（VM 解释器）已验证：`initialize` / `ping` / `tools/list` / `tools/call` / `resources/list` / 未知工具 -32602 / 批数组行 -32600 / 非对象行 -32700 / 数组 arguments -32602 / CRLF 行尾；`editor.save` 把当前场景写成 YAML 到相对路径。

### 8.2 未验证项与已知限制

- **McpServer 独立 native AOT 未通过（已确认阻塞，未冒充解决）**：最小复现

  ```bash
  "$WANG_EXE" build-bin src/McpServer.wang -o build/aot-mcp --no-plugins
  # native AOT backend failed: AOT does not support builtin `Io.ReadLine` yet
  # hint: use `--backend vm` only if you want an interpreter bundle
  ```

  本轮排查过的纯 Wang 替代路径，均不可用：
  - `Io.ReadBytes`：AOT 后端未分派该内建（同样 unsupported），且需要已注册的 IO 句柄。
  - `Fs.open_reader("/dev/stdin")`（或 `/proc/self/fd/0`）：VM 沙箱 containment 直接拒绝，`path escapes the sandbox root`；AOT 的 SysState 走同一套 containment，绕不开。
  - Wang stdlib/内建里没有按 fd=0 打开 stdin 的读取 API。

  未改 C 桥；临时绕过是解释器包（`--backend vm`），其 stdio 管道已实跑通过。要解除阻塞，需要编译器侧补 AOT stdin 读取内建，或放开沙箱对 stdin 伪文件的 containment。

- **空行 / EOF 歧义**：`Io.ReadLine()` 对 EOF 与空行都返回空串，Wang 标准库不暴露 EOF 标志；`McpServer` 循环在空串时退出，因此注入的空行/纯空白行会终止 stdio 会话。进程内 `SessionHandle` 忽略空行，两种用法在此点存在差异，属运行时层限制。
- **Socket / HTTP / SSE 传输未实现**：会话层与 `LineBuffer` 设计上与传输解耦，但仓库内只有 stdin/stdout 循环；TCP / Unix socket / HTTP / SSE 均无代码，未验证。
- **并发安全未承诺**：注册表与会话计数为普通可变字段，无锁；当前只在单线程 stdio 场景使用，未验证多线程共享。
- **无读写超时**：`McpServer` 阻塞在 `ReadLine`，生命周期与超时由宿主负责。
- **JSON 解析失败即终止**：Wang 无 try/catch，`{` 之后的非法 JSON 或 CLI 传入的坏参数会让进程直接退出，不是 -32700 响应。
- **路径与大小写**：MCP 层不拼接路径分隔符，`editor.save`/`editor.load` 路径原样交给文件层；工具/资源名按小写精确字节匹配，不做大小写折叠（与 Linux 大小写敏感语义一致）。
- 未在 Windows / macOS / ARM 本机复跑本轮新增用例；结论仅覆盖 Linux x64。

## 9. 边界

- 没有反射：工具表是显式注册，执行器是显式 if 链；新增工具必须同时加 schema、执行分支和测试。
- `json` 在 Wang 里是内建动态值；注册表不引入第三方 schema 库。
- Wang 无 try/catch：行首是 `{` 但内部 JSON 非法、或 CLI 参数 JSON 非法时，进程直接终止，不会回 -32700；stdin EOF/空行歧义、native AOT 的 `Io.ReadLine` 限制见 8.2。