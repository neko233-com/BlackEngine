# NetSync — 一等可选联机库（纯 Wang）

文件：`src/lib/net_sync.wang`、`tests/net_sync.test.wang`、本文档。其余仓库文件只读；本车道未改 `physics_core` / `fixed_tick` / `physics2d` / `physics3d` / `interface-lock.md`。

目标：**接入联机不改玩法模拟代码**。玩法侧只做两件事——提交定点输入、按 tick 应用；模式选择、延迟、乱序缓冲、重传 id、快照、插值、版本闸门、`frame_hash` 校验、传输替换全在本库。

## 1. 状态标签（遵循 `docs/interface-lock.md` 约定）

| 能力 | 标签 | 证据 / 限制 |
|---|---|---|
| FrameSync：输入序列化 + 序号 + `frame_hash` | `[implemented]` | `tests/net_sync.test.wang`：两输入序列 hash 一致、乱序补齐、双跑一致 |
| StateSync：快照 + 定点 blob + 校验 + 缓冲插值 + 回滚/快进 | `[implemented]` | 快照 tick 0/10 插值 tick 5 得中点；版本拒绝有事件 |
| SinglePlayer（FrameSync 单客户端特例） | `[implemented]` | 两模式同 tick 同 `frame_hash` |
| 显式重传请求 id（纯模型，不真发网络） | `[implemented]` | `FrameSyncCollect` 产出 `RetransmitRequest`，`RequestEncode` 稳定 |
| Transport：Loopback / LocalDuplex | `[implemented]` | 单进程内两侧真收发，`TransportPump` 双向确定性 |
| Transport：SocketStub | `[blocked]` | Wang 无 socket 内置；返回显式 `[blocked] ... wasm excluded`，不静默降级 |
| 协议版本闸门 + 有序事件队列 + 双跑字节一致 | `[implemented]` | 版本不匹配产生 `EventKindVersionRejected`，`HostDigest` 双跑相等 |
| 编辑器双实例联机验收接线 | `[planned]` | 见 §5；当前 editor 二进制未消费本库 |
| RPC / 反作弊 / 权威服务器 / NAT / 加密 | `[planned]` | 仅设计边界，未实现 |

## 2. 核心模型

- **唯一时间源**：`HostStep(host, tick, inputs)`。tick 单调递增；不读墙钟、不读随机源、无顶层 `var`。
- **定点**：`StateSnapshot.Values` 与 `InputFrame` 全部 `int64`；`Q = FixedScale() = 1000000`。插值 `x + (y-x)*alpha/Q`，`alpha ∈ [0,Q]`，无浮点。
- **输入序号**：每客户端从 `1` 开始。`InputFrame.Tick` 是提交 tick；`InputDelay` 由 `FrameSyncCollect(s, tick, delay, clients)` 以 `tick-delay` 取帧。Step 只拒绝未来 tick 的输入。
- **确定性排序**：输入按 `(Tick, ClientId, Sequence, Version, Bits, AxisX, AxisY)`；事件按 `Sequence`；快照按 `Tick`；重传请求按 `(Tick, ClientId, FromSequence)`。无哈希遍历序依赖。
- **校验**：`ConfigValidate` 拒绝非法 mode / `tick_rate>240` / 负延迟 / 非 StateSync 的快照参数 / 未知 transport；`SnapshotBufferPush` 与 `HostSubmitInput` 拒绝版本不一致。
- **字节一致**：`HostDigest` / `FrameSyncDigest` / `SnapshotBufferDigest` / `TransportDigest` 都是固定字段顺序文本，两次同输入运行相等。

## 3. 接入步骤

```wang
import "../src/lib/net_sync.wang" as net;

// 启动：一次
const cfg = net.ConfigNew(net.ModeFrameSync(), 60, 1, 0, 0, net.TransportLocalDuplex());
const init = net.HostInitNew(cfg, 7, 2);   // protocol version=7, 2 clients
Assert(init.Ok);
const host = init.Host;
const stream = net.FrameSyncNew(2);
const tx = net.TransportNew(net.TransportLocalDuplex(), 1, 2);
const rx = net.TransportNew(net.TransportLocalDuplex(), 2, 1);
const clients: List<int64> = List.New();   // 稳定 id 顺序：0,1
clients.Push(0);
clients.Push(1);

// 每 tick：玩法模拟代码不变，只做 (a) 提交输入 + (b) 应用 tick
const f = net.InputNew(client_id, seq, submission_tick, 7, bits, axis_x, axis_y);
Assert(net.HostSubmitInput(host, f).Ok);
net.FrameSyncSubmit(stream, f);                                   // 或来自 TransportRecv
net.TransportSend(tx, 2, net.PacketInput(), net.InputEncode(f));
net.TransportPump(tx, rx);

const c = net.FrameSyncCollect(stream, tick, cfg.InputDelay, clients);
net.HostNoteRetransmits(host, tick, c.Missing);                   // 缺口 -> 重传请求 id
const r = net.HostStep(host, tick, c.Frames);                       // 唯一 tick 应用点
Assert(r.Ok);
Assert(net.HostCheckFrameHash(host, tick, remote_hash).Ok);       // 不一致 -> 事件 + 错误
```

状态同步换配置即可，玩法侧不再提交输入：

```wang
const cfg = net.ConfigNew(net.ModeStateSync(), 60, 0, 5, 2, net.TransportLocalDuplex());
const snap = net.SnapshotNew(7, tick, fixed_point_values);   // int64 Q blob
Assert(net.HostSnapshotPush(host, snap).Ok);
const view = net.HostStateAt(host, tick - cfg.InterpDelay);  // 渲染插值，不喂物理 Step
Assert(view.Tick >= 0);
```

快照回滚 / 快进：`SnapshotBufferRollback(buf, t)` 取最新 `tick<=t`，`SnapshotBufferFastForward(buf, t)` 取最早 `tick>=t`，无匹配返回 `SnapshotEmpty()`（`Tick = -1`）。

## 4. 传输语义

- `TransportNew(kind, local_id, peer_id)`：`Loopback` 强制 `peer_id = local_id`，`Send` 直接进自己 `Inbox`；`LocalDuplex` 要求两端 id 不同，`Send` 进 `Outbox`，`TransportPump(a,b)` 固定顺序 `a→b` 再 `b→a`；`SocketStub` 的 `Status` 为 `[blocked] ...`，`Send` 返回同一错误文本。
- `TransportRecv` 空队列返回 `PacketEmpty()`（`Sequence = -1`）；`TransportDrain` 返回清空包数。
- 未知包种类 / 错目标 id / 队列满都返回 `SyncResult { Ok:false, Error }`，不静默丢弃。

## 5. 验收与边界

- 单元测试双端（`wang 1.0.0`，本机）：见 §6。覆盖两序列一致、乱序补齐、输入延迟、快照插值、版本拒绝、loopback/local duplex 双向收发、socket stub blocked、两模式 hash 一致、hash 不匹配检测、双跑字节一致。
- **编辑器双实例自检**指向 `AGENTS.md` §"帧率解耦与 NetSync 规范"的"编辑器双实例自检"条：一台机器两个 editor 实例（server/client 或双 client + 本机 server），用命令与截图证明两侧 tick / 快照一致。入口：`& $be render editor`（或 `.\build\editor\blackengine.exe`），截图落 `build\shots`。当前 editor 尚未调用本库，标 `[planned]`；本库已用 `HostDigest` 双跑证明单进程可复现。
- 真网络 / 跨机 socket：`[blocked]` — Wang 无 socket 内置，wasm 排除；替换 `Transport` 即可接入宿主提供的通道，业务代码不改。
- RPC、反作弊、签名鉴权、权威服务器裁决、NAT 穿透、加密：`[planned]`，当前版本闸门只是整数 `Version`，不提供身份认证。

## 6. 实测数字（本机，2026-12-11）

| 命令 | 结果 |
|---|---|
| `wang check src\lib\net_sync.wang` | `ok: 1 module(s), 83 function(s), 14 struct(s)` |
| `wang test tests\net_sync.test.wang -j 1` | `13 passed, 0 skipped, 0 failed, 13 total` |
| `wang test tests\net_sync.test.wang -j 1 --native` | `13 passed, 0 failed, 0 unsupported, 1 file(s)` |

AOT 注意：字符串方法（`Contains` / `StartsWith`）的布尔结果用 `Assert(expr)`，不要写 `AssertEq(expr, true)`——后者在本机 native verifier 下触发 `icmp.i64 ... i8` 类型错。