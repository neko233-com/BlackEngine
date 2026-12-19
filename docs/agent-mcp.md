# Agent 接口：MCP 工具面 + CLI + skills

实现：`src/tools/McpRegistry.wang`（协议/注册表）、`src/editor/EditorMcp.wang`（编辑器工具与执行器）、`src/AgentCli.wang`（命令行适配器）。状态口径见 `docs/unity-parity.md`。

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

错误码：-32600 非法请求、-32601 方法不存在、-32602 参数/工具名错误。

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

## 4. stdio transport

`src/tools/McpTransport.wang` + `src/McpServer.wang`：

- NDJSON：一行一个 JSON-RPC 请求，一行一个响应。
- `McpSession` 与传输无关：`session_handle(line) -> line` 可直接接 stdin/stdout、socket 或测试字符串。
- 通知（无 `id`，如 `notifications/initialized`）不产生响应；空行在会话层忽略。
- 非 JSON 对象行返回 -32700；大括号内语法错误的 JSON 会直接报错（Wang 无 try/catch，已文档化）。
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
```

实测输出（节选，Linux x64）：

```text
call editor.stats -> {"id":1,"jsonrpc":"2.0","result":{"entities":4,"gizmo":"translate","mode":"edit","ok":true,"selected":-1,...}}
stats -> tools=12 calls=0 rejected=0
```

输出是单行 `Json.Stringify`（键排序），因此可逐字节断言。`call <tool> [json-args]` 的参数 JSON 由宿主 shell 负责引号转义；非法 JSON 在 Wang 内无 try/catch，进程直接终止（见第 8 节边界）。

## 6. Skills

- 项目级 OpenCode skills 在 `.opencode/skills/`（caveman 系列），配置在 `opencode.json`；见仓库根目录说明。
- 引擎侧 skill 语义 = 工具 + 文档 + CLI 的组合，不引入第二套运行时。

## 7. 验收

| 项 | 状态 | 证据（Linux x64，wang 1.0.0） |
|---|---|---|
| 注册/去重/注销/顺序 | done | `tests/McpRegistry.test.wang` 9/9 |
| initialize / ping / tools.list / tools.call | done | 同上 |
| -32600 缺方法、-32601 未知方法、-32602 未知工具/缺参、不进执行器 | done | 同上（含缺 `method`、缺 `uri`、缺工具名用例） |
| 编辑器 12 工具 + 真实状态修改 | done | `tests/EditorMcp.test.wang` 5/5（VM + native） |
| CLI 适配器 | done | `tools` / `stats` / `call` / `json` 实跑输出（VM + 独立 native AOT） |
| 解释器（VM）+ native AOT 测试后端 | done | 三个测试文件 `wang test --strict --quiet` 与 `--native` 均通过，0 unsupported |
| NDJSON stdio transport（真实进程管道） | done | `tests/McpTransport.test.wang` 5/5；`wang run src/McpServer.wang` 管道多请求多响应，通知不回包 |
| CRLF 行尾裁剪 | done | `tests/McpTransport.test.wang` CRLF 回归用例，响应无残留 `\r` |
| resources/list | done | 2 个资源，stdio 实跑返回 |
| resources/read（实时内容） | done | `editor_mcp` scene 资源返回实时 YAML；registry/transport 用例覆盖 |
| MCP prompts / sampling | planned | 本轮只做 tools + resources |
| 鉴权 / 沙箱授权 | planned | 由宿主与 `platform` 能力层负责 |

### 7.1 Linux x64 实测记录

环境：Linux x86_64，`WANG_EXE=/home/user/Projects/wang/target/release/wang`（wang 1.0.0），`DISPLAY=:99.0`，PATH 含 `/home/user/tools/pwsh`。

```bash
# VM（解释器）
"$WANG_EXE" test tests/McpRegistry.test.wang --strict --quiet -j 4   # 9 passed
"$WANG_EXE" test tests/McpTransport.test.wang --strict --quiet -j 4  # 5 passed
"$WANG_EXE" test tests/EditorMcp.test.wang --strict --quiet -j 4     # 5 passed

# native AOT（Cranelift 原生测试二进制）
"$WANG_EXE" test tests/McpRegistry.test.wang --strict --quiet -j 4 --native   # 9 passed, 0 unsupported
"$WANG_EXE" test tests/McpTransport.test.wang --strict --quiet -j 4 --native # 5 passed, 0 unsupported
"$WANG_EXE" test tests/EditorMcp.test.wang --strict --quiet -j 4 --native    # 5 passed, 0 unsupported

# 独立 AOT 入口（build-bin，--no-plugins）
"$WANG_EXE" build-bin src/AgentCli.wang -o build/aot-cli --no-plugins   # 构建成功
./build/aot-cli/blackengine stats            # tools=12 calls=0 rejected=0
./build/aot-cli/blackengine call editor.stats
```

真实 stdio 管道（VM 解释器）已验证：`initialize` / `ping` / `tools/list` / `tools/call` / `resources/list` / 未知工具 -32602 / 非对象行 -32700 / CRLF 行尾；`editor.save` 把当前场景写成 YAML 到相对路径。

### 7.2 未验证项与已知限制

- **McpServer 独立 native AOT 未通过**：Cranelift AOT 后端尚不支持 `Io.ReadLine`，`wang build-bin src/McpServer.wang --no-plugins` 报 `AOT does not support builtin Io.ReadLine yet`。纯 Wang 内无 stdin EOF/流句柄可桥接，未改 C 桥；临时绕过是解释器包（`--backend vm`，体积约 20.05 MB），其 stdio 管道已实跑通过。
- **空行 / EOF 歧义**：`Io.ReadLine()` 对 EOF 与空行都返回空串，Wang 标准库不暴露 EOF 标志；`McpServer` 循环在空串时退出，因此注入的空行/纯空白行会终止 stdio 会话。进程内 `SessionHandle` 忽略空行，两种用法在此点存在差异，属运行时层限制。
- **Socket / HTTP / SSE 传输未实现**：会话层设计上与传输解耦，但仓库内只有 stdin/stdout 循环；TCP / Unix socket / HTTP / SSE 均无代码，未验证。
- **并发安全未承诺**：注册表与会话计数为普通可变字段，无锁；当前只在单线程 stdio 场景使用，未验证多线程共享。
- **无读写超时**：`McpServer` 阻塞在 `ReadLine`，生命周期与超时由宿主负责。
- **JSON 解析失败即终止**：Wang 无 try/catch，`{` 之后的非法 JSON 或 CLI 传入的坏参数会让进程直接退出，不是 -32700 响应。
- **路径与大小写**：MCP 层不拼接路径分隔符，`editor.save` 路径原样交给文件层；工具/资源名按小写精确字节匹配，不做大小写折叠（与 Linux 大小写敏感语义一致）。
- 未在 Windows / macOS / ARM 本机复跑本轮新增用例；结论仅覆盖 Linux x64。

## 8. 边界

- 没有反射：工具表是显式注册，执行器是显式 if 链；新增工具必须同时加 schema、执行分支和测试。
- `json` 在 Wang 里是内建动态值；注册表不引入第三方 schema 库。
- Wang 无 try/catch：行首是 `{` 但内部 JSON 非法、或 CLI 参数 JSON 非法时，进程直接终止，不会回 -32700；stdin EOF/空行歧义、native AOT 的 `Io.ReadLine` 限制见 7.2。