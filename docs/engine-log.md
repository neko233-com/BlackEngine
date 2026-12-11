# EngineLog — 显式状态日志 / Console 重定向

状态：**[implemented]**（纯 Wang 内存 sink；解释器 + native AOT 双端 9/9）。
真平台原生输出 **没有实现**，见 §4：`[planned]` / `[blocked]`；本机只跑 Windows，其他平台 **未验证**。

## 1. 为什么不用内置 `log`

Wang 内置 `Log.*`（PascalCase builtin）可用，但：

- 状态是进程全局的，多实例/多场景无法隔离；
- native AOT 对 `Log.InfoFields` / `Log.Event` 报 unsupported（`wang/docs/logging.md`）；
- 没有按 level/module/substring 的路由与显式 sink 列表。

`src/core/engine_log.wang` 不依赖内置 `Log`：logger 由 `LogCreate` 返回，状态全部挂在实例上；
时钟由调用方注入；sink 回调用显式 id + if 链分发，无函数指针、无全局可变、无墙钟、无随机源。

## 2. 公开 API（全部 PascalCase）

| API | 返回 | 说明 |
|---|---|---|
| `LogCreate(min_level, fmt, clock_ms, ring_capacity) -> EngineLog` | logger | `min_level`: trace/debug/info/warn/error/off；`fmt`: text/json；`clock_ms`: 注入的 epoch 毫秒；`ring_capacity`: 默认环形容量（0=不限） |
| `LogCreateForPlatform(platform, min_level, fmt, clock_ms, capacity) -> EngineLog` | logger | 预置该平台约定 sink（仍是内存抽象） |
| `LogWrite(l, level, module, message) -> bool` | 是否过闸 | 非法 level 返回 false + 错误码；低于阈值或 `off` 记为 gated；写入成功递增 seq |
| `LogAddSink(l, id, kind, target, capacity) -> bool` | 是否添加 | kind: memory/file/console/null；重复 id、非法 kind、负容量显式拒绝 |
| `LogRoute(l, id, level, module, substring, sink_id) -> bool` | 是否添加 | 三条件 AND；`""`/`-1` 为通配；sink_id 必须已存在；重复 id 拒绝 |
| `LogFlush(l) -> string` | 快照文本 | 逐 sink 帧：`sink=… kind=… target=… callback=… count=… dropped=…`，后跟载荷；非破坏性 |
| `LogDump(l) -> string` | 载荷文本 | 只拼接各 sink 行，按 sink 插入顺序；非破坏性 |
| `LogStats(l) -> string` | 统计文本 | 固定 key 顺序；供哈希/断言使用 |
| `LogCapability(platform) -> string` | 能力描述 | `platform=… sink=… real=[planned\|blocked] capability=0 known=…` |

辅助 getter：`LogSinkLines/Count/Dropped/Callback`、`LogWritten/Gated/Emitted/Dropped/Unrouted/Flushes/LastCode/LastError`、
`LogLevelCode/Name`、`LogClockText`、`LogDefaultSink`、`LogCapabilityFlag`（平台是否被识别）、
`LogNativeOutputEnabled`（恒 false，原生输出未接）、错误码 `LogOkCode/LogErrLevelCode/…`、
回调常量 `LogCallbackRingCode/FileCode/ConsoleOutCode/ConsoleErrCode/NullCode`。

## 3. 语义

- **级别门控**：`trace(0) < debug(1) < info(2) < warn(3) < error(4) < off(5)`；`code >= min_level` 才写。
- **格式**：
  - `text`：`2025-12-10T13:20:00.000Z INFO  [module] message\n`（%-5level，UTC）。
  - `json` 子集：一行一对象，固定键序 `timestamp / level / module / message / seq`；对 `"`、`\`、`\n` 做最小转义；
    只支持扁平字符串字段，不是完整 JSON 值类型。
- **sink**：`memory`（环形，容量满覆盖最旧行并计 dropped）、`file` / `console`（内存行缓冲，`target` 只是逻辑标签）、
  `null`（只计数）。回调 id：1 ring / 2 file / 3 console-out / 4 console-err / 5 null；`sink_emit` 用 if 链分发，未知 id 显式 no-op。
- **路由**：无规则时所有 enabled sink 都收；有规则时只有命中的规则目标收（重定向），未命中记 `unrouted`；
  多规则命中同一 sink 去重，只写一行。`null` sink 用于显式丢弃。
- **时间戳**：`LogCreate` 注入 `clock_ms`；`iso_utc` 是纯 civil-date 换算（无 `Host`/无墙钟），同钟同字节。
- **文件/控制台**：只在内存里攒行；`LogFlush` / `LogDump` 返回字节由调用方决定是否落盘。本模块不打开文件、不调用宿主 IO。

## 4. 平台默认 sink 约定（真输出未接）

| 平台 | 默认 sink（逻辑标签） | 真平台 API | 状态 |
|---|---|---|---|
| windows | `console:stderr` | OutputDebugString / 事件日志 | `[planned]` — 未接 FFI |
| linux | `console:stdout` | syslog | `[planned]` — 未验证 |
| android | `console:logcat` | `__android_log_print` / JNI | `[blocked]` — 无 Android 桥 |
| ios | `console:nslog` | NSLog / os_log | `[blocked]` — 无 ObjC 桥、本机无设备 |
| web | `console:browser` | `console.log` | `[planned]` — wasm 宿主无日志绑定 |

`LogCapability` 对五个平台都给 `capability=0`（只有确定性内存缓冲）；`LogNativeOutputEnabled` 恒 `false`。
这些平台状态是设计口径，不是实测输出；除 Windows 外本机均无环境验证。

## 5. 验证（只跑本车道，未跑全量）

本机 `C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe`，工作目录仓库根：

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\core\engine_log.wang            # ok: 1 module(s), 60 function(s), 3 struct(s)
& $w check tests\engine_log.test.wang          # ok: 2 module(s), 70 function(s), 3 struct(s)
& $w test tests\engine_log.test.wang -j 1 -v          # 9 passed, 0 skipped, 0 failed
& $w test tests\engine_log.test.wang -j 1 --native -v # native: 9 passed, 0 failed, 0 unsupported
```

双跑用例 `double_run_is_byte_identical_and_sha256_matches` 从全新 logger 各跑一遍相同操作序列，
先断言 `LogDump + LogStats + LogFlush` 字节相等，再断言 `Crypto.Sha256` 相等；双端同哈希：

```text
b008b36a32f89a772cff777d2b090b4465cc6ed65d6fe40527a9e9458ba08fee
```

覆盖：级别门控、路由（level/module/substring + 去重）、环形上限与 dropped、重定向与 null 丢弃、
json 键序与转义、越界/重复拒绝、能力矩阵、Flush 帧与 Stats 稳定性。
全量套件按要求未跑 → **未验证**。

## 6. 边界与集成

- 时钟必须注入；调用方不注入就无法得到稳定时间（本模块不读系统时间）。
- 不写真实文件/控制台；`file`/`console` 是确定性抽象，真输出另起车道接平台桥并单独验证。
- JSON 是子集：扁平字符串字段；嵌套对象/数组/数字字段 `[planned]`。
- 等级名、模块名、消息大小写敏感；消息内字面 `{` 用 Wang 原始串 `r#"{"#` 之类绕开插值。
- 本车道只新增三文件；`docs/interface-lock.md` 未改。整合者需在此文件模块表登记本模块与上述 API（本车道只读，不能写）。