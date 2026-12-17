# 本机 WebSocket 双人测试房间

仅开发者显式启动。服务不加载工程，不写入玩家存档或自动连接游戏，也不提供公网身份认证。使用 Windows 的 PowerShell 7.5+、.NET HttpListener 和 WebSocket：

```powershell
pwsh -NoProfile -File tools/serve-sync.ps1 -Port 17841
# 另一个终端：自选端口、独立 job，真实客户端集成测试
pwsh -NoProfile -File tools/test-sync.ps1
```

启动就绪输出 `READY ws://127.0.0.1:17841/sync`；Ctrl+C 或 Stop-Job 结束，不能占用已有的监听端口。只接受回环 IPv4、对应 Host 和精确路径 `/sync`。拒绝 Origin 头（不开放跨站浏览器调用）。HTTP.sys 若存在本机保留策略，请改用空闲获准的端口；工具不会更改防火墙或保留策略。

## Windows 原生双开 [partial]

在 Editor 中手动点击 **Tools → Start sync server**，等 WS :17841 变绿，再选择 **Tools → Duo mode**，保存后按 F6，确认可信工程。默认 Independent 不联网。两席由同一个 Game.exe 启动，各有自己的进程和日志。不会开公网监听。联机时退出任一席或关闭服务即结束整局。要重开，请确认服务并按 F6。切去 Scene、最小化或隐藏其中一个游戏视图不暂停房间；隐藏席位提交中立输入，停止绘制。

也可先按前文启动服务，在引擎根目录创建并构建可信的 gameplay 工程，再在两个终端分别运行。以下用新的测试目录，不要覆盖已有工程或存档：

```powershell
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -Project build/net-demo
# 可选：仅在新工程中加入双角色示例。省略这一步即由两席共同操作主角。
Copy-Item -LiteralPath examples/duo/duo.wang -Destination build/net-demo/src/duo.wang
pwsh -NoProfile -File tools/templates.ps1 -Action Build -Project build/net-demo -GraphicsBackend d3d12
New-Item -ItemType Directory build/net-slots
# 终端 A
& ./build/net-demo/build/player/Game.exe --player-id p1 --profile-root "$PWD/build/net-slots" --sync frame --room islands
# 终端 B
& ./build/net-demo/build/player/Game.exe --player-id p2 --profile-root "$PWD/build/net-slots" --sync frame --room islands
```

- **帧同步（2D、3D）**：只接受按顺序确认的 8 位输入。按位或是默认策略，两席操作同一主角。每对输入推进一次 Wang 玩法，不按系统时间补帧。等待对端时不会反复消费短按。没有预测或回滚，不承诺固定网络帧率。
- **项目自定义帧同步**：将[双人示例](../examples/duo/duo.wang)复制到新 demo3d gameplay 工程的 `src/duo.wang`，重新构建。P1 移动角色、按空格拾取、R 重置；P2 的 WASD 移动第一颗宝石，已拾取时冻结。回调 `frame(session, tick, p1, p2)` 每次接收同样的两席输入，按键位见[输入约定](player-gamepads.md)。返回 68 个有限数字，不符合约定则中止，不回退到默认合并。此源文件仅在 Windows 目标生成双开入口，不改变单开入口。**修改项目源码会改变独立存档的兼容摘要**，不要拿活跃工程测试。
- **状态同步（仅 3D）**：两条命令均改为 `--sync state`。P1 模拟并发布；P2 仅显示，不运行副本游戏逻辑推进，也不能控制 P1。消息含 69 个 int32：第一个为 `phase | (buttons << 9)`（相位 0..359），其余是 68 个 float32 姿态标量的原始位。接收检查序号、长度、相位、按键、有限性和绝对值上限 10⁶。它不是完整世界同步或异构平台存档。
- 普通双开仍使用独立存档。联机只使用本次构建，不恢复或写入 `state.bin` 和 `player.json`，不应用可能分歧的账号离线更新。开发工具并非公网认证。端口默认为 17841，手动命令可追加 `--port 1024..65535`。未配对或无进度 30 秒、连接失败、乱序、服务器拒绝或对端退出均中止；重新配对要新开两进程。
- 诊断：账号目录中的 player.log 记录 sync-ready、sync-frame / sync-state（首次、每 30 tick 或按键变化）和 sync-failed。value 为已处理 tick，renderer 字段承载输入、相位和姿态指纹；2D 的 z 表示平面第二坐标。签名用于本地对照，不能代替画面验收。

### 在 Editor 中暂停和单步

联机双开就绪后，按 **Ctrl+Shift+P** 让两席一起暂停或继续；**Ctrl+Alt+P** 前进一个网络 tick。若正在播放，先等已在途的数据被双方确认，再执行这一步。该步是一次同步输入或一次权威快照，不是强制覆盖项目自己的速度或暂停逻辑。切到 Scene 不会解除暂停。独立控制、断线重连及存档不是这条调试通道的功能。

检查两席标题中的 tick，底栏显示姿态和可选粒子摘要。相同 tick 不同摘要会在 Console 报错，取消尚未执行的连点，不自动恢复。玩家日志每次首次停稳写一条 `sync-hold`；从暂停放行的 tick 强制写 `sync-frame` 或 `sync-state`，有粒子时另写 `sync-vfx`。不把每次保活计成一次暂停。

### 回归

```powershell
pwsh -NoProfile -File tools/windows/test-sync-players.ps1 -StateSoakSeconds 125
pwsh -NoProfile -File tools/windows/test-sync-players.ps1 -Sprites
pwsh -NoProfile -File tools/windows/test-sync-players.ps1 -CustomDuo -GraphicsBackend wgl
pwsh -NoProfile -File tools/windows/test-sync-protocol.ps1 -Project build/net-demo -GraphicsBackend d3d12
```

[进程测试](../tools/windows/test-sync-players.ps1)使用全新项目，在本机真实双窗口中向自身 HWND 投递消息，核对姿态、断开、隐藏恢复和存档隔离；[协议测试](../tools/windows/test-sync-protocol.ps1)使用已构建的可信 3D 工程和临时回环服务，检查参数、重定向、断连、畸形快照和重放拒绝。两者不替代安装器或实际硬件输入验证。

## 客户端协议

每条消息是 UTF-8 JSON 对象，最多 4096 字节，可分片；拒绝额外字段和重复键。最多 32 条并发连接，120 秒无有效活动断开。成功加入、有效输入或快照、被动 state 观察者成功接收快照，以及有效的双席保活均算活动。无效消息不续期。示例中每一行都是独立消息。

1. 开两个连接，分别发送：

```json
{"op":"join","room":"demo","seat":"p1","mode":"frame"}
{"op":"join","room":"demo","seat":"p2","mode":"frame"}
```

room 区分大小写，仅 1..32 位字母、数字、下划线或减号；seat 限 p1/p2。先到者选择模式，服务器单独返回相同字段但 op 为 joined；第二人进入后双方都收到 `{"op":"ready","tick":0}`。房间已满返回 occupied，模式不一致返回 mode。收到 ready 后才提交。

2. **帧同步**：各自每 tick 提交一次 0..65535 按键掩码，顺序不限。服务器只缓存下一 tick，收齐后按 p1、p2 规范顺序给双方发送相同文本；客户端按相同 tick 推进自己的模拟。示例：

```json
{"op":"input","tick":1,"buttons":7}
{"op":"input","tick":1,"buttons":0}
{"op":"frame","tick":1,"p1":7,"p2":0}
```

3. **状态同步**：另开房间，双方 join 时改为 `"mode":"state"`。只有 p1 能发权威快照，state 是长度 1..128 的有符号 int32 数组，双方都收到同一帧；p2 无写权限。示例：

```json
{"op":"state","tick":1,"state":[5,-7,11]}
```

4. **暂停确认**：P1 停止提交下一 tick，等待已有提交的回声，然后发送 `{"op":"hold","tick":N}`，N 为当前已完成 tick（刚配对时为 0）。服务把确认发给两席，不推进帧号。P2 发起返回 `authority`，错误 tick 返回 `tick`，P1 已提交但未配齐返回 `pending`。若 P2 已提交下一帧输入，保留到下一次放行，不覆盖或重放。暂停中仍按住的键可用于单步，不累计已经松开的轻触。P1 每 5 秒刷新一次确认；双方收到后保持本地会话活跃。服务端只转发确认，真正的暂停取决于 P1 不提交新数据。复验用 `pwsh -NoProfile -File tools/test-sync.ps1 -HoldSoak`。

玩法 tick 从 1 连续递增，最大 2147483647。失败返回如 `{"op":"error","reason":"tick"}`，过期、跳帧、重复、非法包不推进 tick。任一连接关闭，另一方收到如 `{"op":"reset","left":"p1"}`；旧输入清空，留守方须等待重新配对的 ready 再从 1 开始。双方离开即销毁房间。此工具负责配对和转发，不承担业务校验、回滚、世界模拟、丢包重传或账号授权。

本机验证：tools/test-sync.ps1 同时打开两个房间、四个真实 ClientWebSocket，并建立替补连接。已验证跨房隔离、座位冲突、等待双方、分片、帧序、重复字段、状态写权限、断线清空、正常关闭及停止 job 后再次绑定同一前缀。未验证其他系统或互联网部署。
