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
- 通知（无 `id`，如 `notifications/initialized`）不产生响应；空行忽略。
- 非 JSON 对象行返回 -32700；大括号内语法错误的 JSON 会直接报错（Wang 无 try/catch，已文档化）。
- 资源：`resource_register` 注册元数据，`resources/list` 返回；`resources/read` 仍 planned。

实跑（真实进程管道）：

```powershell
Get-Content .wang-tmp\mcp_in.ndjson | & $w run src\McpServer.wang
```

```text
{"id":1,...,"result":{"capabilities":{"resources":{},"tools":{}},"protocolVersion":"2025-06-18","serverInfo":{"name":"blackengine","version":"0.3.0"}}}
{"id":2,...,"result":{"tools":[...5 tools...]}}
{"id":3,...,"result":{"ok":true,"selected":1}}
{"id":4,...,"result":{"resources":[{"uri":"blackengine://scene",...},{"uri":"blackengine://editor/stats",...}]}}
```

## 5. CLI

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w run src\AgentCli.wang -- tools
& $w run src\AgentCli.wang -- stats
& $w run src\AgentCli.wang -- call editor.scene.list
& $w run src\AgentCli.wang -- json '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
```

实测输出（节选）：

```text
call editor.stats -> {"id":1,"jsonrpc":"2.0","result":{"entities":4,"gizmo":"translate","mode":"edit","ok":true,"selected":-1,...}}
stats -> tools=5 calls=0 rejected=0
```

输出是单行 `Json.Stringify`（键排序），因此可逐字节断言。

## 6. Skills

- 项目级 OpenCode skills 在 `.opencode/skills/`（caveman 系列），配置在 `opencode.json`；见仓库根目录说明。
- 引擎侧 skill 语义 = 工具 + 文档 + CLI 的组合，不引入第二套运行时。

## 7. 验收

| 项 | 状态 | 证据 |
|---|---|---|
| 注册/去重/注销/顺序 | done | `tests/McpRegistry.test.wang` 5/5 |
| initialize / tools.list / tools.call / ping | done | 同上 |
| 未知工具 -32602、未知方法 -32601、不进执行器 | done | 同上 |
| 编辑器 12 工具 + 真实状态修改 | done | `tests/EditorMcp.test.wang` 5/5（VM + native） |
| CLI 适配器 | done | `tools` / `stats` / `call` 实跑输出 |
| 解释器 + native AOT | done | 两个测试文件均 `--native` 通过 |
| NDJSON stdio transport（真实进程管道） | done | `mcp_transport` 3/3；`Get-Content ... | wang run src\McpServer.wang` 四个请求四个响应 |
| resources/list | done | 同上，2 个资源 |
| resources/read（实时内容） | done | `mcp_registry` 6/6、`editor_mcp` 4/4、`mcp_transport` 4/4；编辑器 scene 资源返回实时 YAML |
| MCP resources / prompts / sampling | planned | 本轮只做 tools |
| 鉴权 / 沙箱授权 | planned | 由宿主与 `platform` 能力层负责 |

## 8. 边界

- 没有反射：工具表是显式注册，执行器是显式 if 链；新增工具必须同时加 schema、执行分支和测试。
- `json` 在 Wang 里是内建动态值；注册表不引入第三方 schema 库。