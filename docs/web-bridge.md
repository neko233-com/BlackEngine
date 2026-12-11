# Web 桥接：LocalStorage 门面 + WebSocket 消息层

> 口径：本文件只描述 **Wang 侧纯逻辑** 与协议对齐。`[implemented]` 一律有本机命令与数字佐证；
> 真浏览器连接、wasm 内 net/ws、跨会话持久化一律写 `[blocked]` / 未验证，不冒充真机。

## 1. 本轮交付

| 文件 | 角色 |
|---|---|
| `src/web/local_storage.wang` | 纯 Wang 确定性键值存储门面；显式 `LocalStore` 状态，无全局 |
| `src/web/ws_bridge.wang` | 纯 Wang WebSocket 消息层；显式 `WebSocketState` + 队列，纯 `(state, input)` 转移 |
| `tests/web_bridge.test.wang` | 7 个 `@test`，解释器 + native 双跑 |
| `web/bridge.mjs` | Node/浏览器桥接骨架；导出与 Wang 对齐的确定性编解码；无浏览器 SKIP |

**公开 API 全部 PascalCase**（Java/C# 风格），内部实现保留 snake_case 辅助函数：

- `local_storage.wang`：`LocalStorageNew` / `LocalStorageGet` / `LocalStorageSet` /
  `LocalStorageRemove` / `LocalStorageKeys` / `LocalStorageClear` / `LocalStorageSize` /
  `LocalStorageToText` / `LocalStorageFromText`（结果类型 `LocalStore`、`StorageGet`）。
- `ws_bridge.wang`：`WebSocketNew` / `WebSocketConnect` / `WebsocketConnect`（同义别名）/
  `WebSocketSend` / `WebSocketQueue` / `WebSocketPoll` / `WebSocketDrain` /
  `WebSocketDisconnect` / `WebSocketReconnect` / `BridgeEncode` / `BridgeDecode` /
  `BridgeCapability` / `WebSocketUnsupportedReason`（结果类型 `WebSocketState`、
  `BridgeFrame`、`BridgePoll`）。

**内置命名空间是精确小写 snake_case key**：`Json.Object()`、`List.New()`、`Json.Stringify()`
等不能写成 `Json.Object()`；Wang 会把 `IO.Println` 之类的大小写改写报成 unknown variable。
门面是 **Wang 侧包装**，不是重命名内置。真实 ws 内置 key 仍是 `WebsocketConnect` / `WebsocketSend` /
`WebsocketRecv` / `WebsocketDisconnect`，本模块**从不直接调用**它们。

## 2. 设计边界

- **无全局状态**：`LocalStore` / `WebSocketState` 由调用方持有并显式传入；不依赖 `let` 全局
  持有的可变对象（AOT 下不跨调用持久化）。
- **确定性**：不读墙钟、不用随机源；重连是**显式调用** `WebSocketReconnect`，无自动定时器与
  隐式退避。`attempts` 只计显式尝试次数。
- **不做静默降级**：`LocalStorageGet` 未命中返回 `StorageGet.found == false`（不会伪装成空串）；
  `LocalStorageRemove` 未命中返回 `false`；`WebSocketSend` 非 `open` 状态返回 `false` 并写
  `last_error`；`WebSocketQueue` 拒绝非法帧。
- **能力标志显式传入**：`WebSocketNew(capability: bool)`。Wang 无 try/catch，无法“试着调用
  ws 内置再捕获错误”，所以不探测、不猜测。`BridgeCapability(false)` 返回明确错误串：
  ```
  `WebsocketConnect` is not available in the WebAssembly runtime (wasm32 build excludes net/ws); no real socket attempted
  ```
  `WebSocketConnect` 在该标志下把状态置为 `unsupported`，绝不假装连上。
- **协议**：NDJSON，帧信封 `{"v":1,"seq":<n>,"t":<kind>,"p":<text>}`，键序固定
  `v, seq, t, p`；存储行 `{"k":<key>,"v":<value>}` 按 key 排序输出。`web/bridge.mjs` 的
  `encodeFrame` / `encodeEntry` 用同一键序，`JSON.stringify` 保持插入顺序，两边字节一致。
- **持久化文本由调用方搬运**：`LocalStorageToText` → 原生侧 `Fs.WriteString` / 浏览器侧
  `localStorage.setItem`；反向用 `LocalStorageFromText`。本模块**不 import fs/os/net/ws**，
  因此 wasm 安全。只接受 `LocalStorageToText` 产出的文本：深度畸形 JSON 在 `Json.Parse` 处是
  fatal（Wang 无 try/catch），这是明确记录的边界。

## 3. 已验证（本机命令 + 数字）

环境：Windows x64，wang 1.0.0 debug 构建
`C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe`。

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\web\local_storage.wang
& $w check src\web\ws_bridge.wang
& $w test tests\web_bridge.test.wang -j 1
& $w test tests\web_bridge.test.wang -j 1 --native
node --check web\bridge.mjs
node web\bridge.mjs
```

实测输出：

```
check src\web\local_storage.wang: ok: 1 module(s), 13 function(s), 2 struct(s)   [exit 0]
check src\web\ws_bridge.wang:      ok: 1 module(s), 13 function(s), 3 struct(s)   [exit 0]
interpreter: 7 passed, 0 skipped, 0 failed, 7 total                              [exit 0]
native:      7 passed, 0 failed, 0 unsupported, 1 file(s)                        [exit 0]
node --check web\bridge.mjs: exit 0
node web\bridge.mjs:
  PASS | bridge protocol encode/decode | {"v":1,"seq":7,"t":"msg","p":"hello"}
  PASS | bridge storage entry round-trip | {"k":"b","v":"2"} ; {"k":"a","v":"1"}
  SKIP | no browser localStorage verified (Node global APIs do not count)
  SKIP | no browser WebSocket connection verified (Node global WebSocket does not count)
  exit 0
```

覆盖点：键排序（插入序与排序序分离，返回副本）、未命中显式结果、set/get/remove/clear/size
统计、文本往返字节一致（含换行值）、两次运行逐字节一致；帧编解码往返与版本号拒绝、
capability=false 的显式错误、connect/send/queue/poll/drain/disconnect/reconnect 状态机与计数。

**跨后端一致**：同一测试文件在解释器与 native AOT 下均 7/7 通过 → 纯逻辑路径无后端分叉。

## 4. 阻塞 / 未验证

- `[blocked]` **真浏览器 WebSocket 连接**：未验证。需要 HTTP 服务 + 浏览器自动化；本机无
  Playwright/Puppeteer，`web/validate.mjs` 的浏览器段也只做 SKIP。`web/bridge.mjs` 只提供
  骨架与确定性编解码，Node 全局 `WebSocket` 存在**不等于**浏览器连接已验证。
- `[blocked]` **wasm 内 net/ws**：wasm32 构建排除 net/ws 内置；调用会返回
  `is not available in the WebAssembly runtime`。本车道仅用显式 capability flag 表达边界，
  没有在 wasm 里跑过 ws，也没有伪装成可用。
- 未验证 **localStorage 跨会话持久化**：没有真浏览器页面与刷新流程；只验证了文本表示与
  往返确定性。浏览器 `localStorage.setItem/getItem` 的真实读写未跑。
- 未验证 **与 wang wasm bundle 的端到端串联**：`bridge.mjs` 目前是骨架，未把
  `WebSocket.onmessage` 真正喂进 wasm 导出函数；该串联需要宿主桥改动，超出本车道范围。

## 5. 状态标签

- Wang 侧纯逻辑（存储门面 + 消息层 + 协议往返）：`[implemented]`，命令与上表数字佐证。
- 跨后端一致（解释器 / native AOT）：`[implemented]`，7/7 vs 7/7。
- 真浏览器 WebSocket：`[blocked]` — 缺浏览器自动化。
- wasm 内 net/ws：`[blocked]` — 运行时排除，显式错误为唯一诚实行为。
- 持久化跨会话：`未验证` — 仅文本往返通过。