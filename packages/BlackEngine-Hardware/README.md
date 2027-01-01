# BlackEngine Hardware

`src/Controller.wang` 为每个输入设备维护一份状态。USB、串口或系统手柄宿主可将自己的报告转换为 `Pad.Sample`，自定义低功耗蓝牙设备使用 `src/Bluetooth.wang` 的通知解码器。Web 平台的 GATT 连接由 [Bluetooth.mjs](../../web/Bluetooth.mjs) 管理。引擎不会在导入包或打开工程时扫描设备。

## 接入设备

1. 为每个设备创建 `Controller.New(timeout)`，以宿主使用的同一计时单位指定失效间隔。游戏回放应使用固定输入 tick。接收真实通知时也可使用单调宿主时钟，并只把采样后的操作送入模拟。
2. 在连接前用 `Bind(slot, mask)` 设置映射。0 到 6 号槽默认为左、右、上、下、西、北、南，掩码依次为 1、2、4、8、16、32、64。0 解绑，组合掩码上限为 127。128 留给宿主显式重置。见[现有手柄约定](../../docs/player-gamepads.md)。
3. `Attach()` 返回本次连接的代号。蓝牙回调向 `Bluetooth.Notify(pad, generation, tick, packet)` 传递该代号。自定义宿主可直接调用 `pad.Sample(generation, tick, seq, buttons, x, y)`。重复包、乱序包、无效值和过期连接的回调被丢弃。
4. 每个模拟 tick 调用 `Frame(tick)` 读取按住状态和两次采样间发生的短按。按事件操作的游戏可改用 `TakePressed()` 和 `TakeReleased()`，在无包时调用 `Expire(tick)`。多设备用 `Controller.Merge(a,b)` 按位合并。断线或失焦时 `Detach(generation)`，清除残留状态。
5. 可选震动由 `Bluetooth.Rumble(strength, durationMs)` 编码，强度 0…255，时长为 0…1000 ms 且是 10 的倍数。非法参数返回空缓冲区。只在设备明确支持同一协议时调用 `BluetoothLink.write`，游戏样例只订阅输入。

## 自定义 BLE 控制器协议 v1

| 项目 | UUID | 说明 |
| --- | --- | --- |
| 广播服务 | `b1ac0001-4f57-4e47-8000-6e656b6f3233` | 设备需广播该服务 |
| 输入 | `b1ac0002-4f57-4e47-8000-6e656b6f3233` | Notify 或 Indicate |
| 可选输出 | `b1ac0003-4f57-4e47-8000-6e656b6f3233` | Write 或 Write Without Response |

完整输入包为 5 字节 `[1, seq, buttons, x+128, y+128]`。轴范围 -127…127，右和下为正。幅度达到 45 激活，回落到 32 释放。序号按 256 回绕，只接受向前 1…127 的增量。设备应在变化时和超时前发送全量状态。例如 `01 07 02 80 80` 按右，`01 08 00 80 80` 松开。输出包为 `[1, 1, strength, durationMs/10]`。

## 浏览器宿主

在支持 [Web Bluetooth](https://developer.chrome.com/docs/capabilities/bluetooth) 的安全上下文中，由用户点击连接并选择设备。把服务和特征 UUID 作为 `profile.service`、`profile.input`、可选的 `profile.output` 传给 `BluetoothLink.open(profile, onReport, onLost)`。其他协议使用自己的 UUID 和解码器。系统已经识别的蓝牙或 USB 标准手柄使用 [Gamepad API](https://developer.mozilla.org/en-US/docs/Web/API/Gamepad_API/Using_the_Gamepad_API)，无需自定义 BLE 服务。

[BenchPlayer.html](../../web/BenchPlayer.html) 是图形项目使用的薄宿主。由本地 Wang 进程提供画面和输入处理。支持一个标准手柄和一个自定义 BLE 链接。BLE 仅映射四个方向的按下沿。网页未获得权限或设备断开时仍可使用键盘和方向按钮。

## 验证范围

引擎根目录执行 `CWANG=0 wang run tools/be.wang -- test hardware`，按仓库规则配置 WANG_EXE。合成输入覆盖序号、死区、重映射、短按、过期与断线。真实配对、射频链路、震动和设备兼容性需另行验收。当前提供 Web GATT 宿主，不包含原生 CoreBluetooth、WinRT、BlueZ 或经典蓝牙协议栈。
