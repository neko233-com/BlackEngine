# BlackEngine Hardware

`src/Controller.wang` 为每个输入设备维护一份状态。USB、串口或系统手柄宿主可将自己的报告转换为 `Pad.Sample`，自定义低功耗蓝牙设备使用 `src/Bluetooth.wang` 的通知解码器。Web 平台的 GATT 连接由 [Bluetooth.mjs](../../web/Bluetooth.mjs) 管理。引擎不会在导入包或打开工程时扫描设备。

## Apple Silicon 原生宿主

[macOS 宿主](../../platforms/macos/hardware/)负责系统回调和设备写入，[Native.wang](src/Native.wang) 在游戏进程内处理输入、会话与震动优先级。两端只通过子进程的专用标准流通信，不监听网络端口。普通 Wang 构建不启动设备，也不需要 Swift。需要编译可选宿主时使用 Apple Silicon Mac 上的 Xcode Command Line Tools 和 macOS SDK。

在引擎根目录执行。示例用 PATH 上的 Wang 启动 CLI，由 `WANG_EXE` 指向官方 1.0.11。构建命令要求全新的输出目录，并进行本地 ad-hoc 签名校验。

```sh
export WANG_EXE="$HOME/.local/share/wang/versions/v1.0.11/wang"
export CWANG=0
wang run tools/be.wang -- hardware build-apple build/my-hardware
HOST="$PWD/build/my-hardware/BlackEngineHardware.app/Contents/MacOS/HardwareHost"
"$HOST" --status
"$HOST" --pad
```

宿主每次只选择一个输入源。默认启动随附的 [Wang 监视器](examples/Monitor.wang)，终端会显示按住、按下、松开掩码。Ctrl+C 退出。`--status` 只列编译进宿主的功能，不检查实际连接。

| 参数 | 适配方式 | 输出能力 |
| --- | --- | --- |
| `--pad` | [GameController](https://developer.apple.com/documentation/gamecontroller/gccontroller) 选中系统已识别、带扩展布局的首个有线或蓝牙手柄。先在系统设置中配对。 | 按设备能力使用 [Core Haptics](https://developer.apple.com/documentation/gamecontroller/gcdevicehaptics)，优先左右握柄，支持单通道降为较大强度 |
| `--scan` | [CoreBluetooth](https://developer.apple.com/documentation/corebluetooth/cbcentralmanager) 在 10 秒内列出广播下方服务的设备 UUID，首次使用可能需要系统授权 | 只发现，不连接 |
| `--ble UUID` | 仅连接指定 UUID，发现特征后订阅通知，断线后重新查找同一设备 | 可选 v1 输出特征 |
| `--hid VID PID` | [IOHIDManager](https://developer.apple.com/documentation/iokit/iohidmanager_h) 按十六进制 VID/PID 选择手柄、摇杆或多轴控制器。读取 X/Y、四向或八向帽、独立十字键和按钮 1/3/4 | 只读，不向未知 HID 写入私有命令 |
| `--usb VID PID` | 明确选择 USB 厂商自定义 HID。主使用页 0xFF00，无编号的 5 字节 v1 报告 | 仅最大输出报告为 4 字节的 v1 固件 |
| `--serial /dev/cu.usbmodem…` | 指定 USB CDC 串口，亦支持 cu.usbserial 前缀，115200 波特、原始模式。每行 10 个十六进制字符，支持 LF 或 CRLF | v1 的 4 字节转成 8 个小写十六进制字符加换行 |
| `--stream` | 使用同一串口帧格式从标准输入接收，可接外部设备适配器，无需蓝牙权限 | 标准输出 |

**震动默认关闭**。只有在已确认输出协议时才在模式前添加 `--allow-rumble`。例如 `"$HOST" --allow-rumble --pad` 在支持震动的手柄上按南键会请求 80 ms 的短反馈。只有 `--pad` 使用系统手柄震动。自定义 BLE、USB 和串口均需要 v1 固件，通用 HID 不尝试猜测设备的震动格式。

## Linux x64 与 Windows x64 可选宿主

Linux 适配器使用 evdev / FF_RUMBLE、hidraw、USB CDC 及 BlueZ 系统总线；Windows 使用系统 XInput、HID、USB CDC、Bluetooth GATT API，不引入额外 XInput/Bluetooth DLL。所有物理设备均须由应用显式选择；`--status` 仅列编译能力，不枚举设备。

```sh
CWANG=0 wang run tools/be.wang -- hardware build-linux build/my-hardware-linux
CWANG=0 wang run tools/be.wang -- hardware build-windows build/my-hardware-win
```

Linux 宿主可在 Linux x64 使用系统 C 编译器和 systemd 开发头文件；Mac 的交叉验证可使用已有 Kiri 兼容上下文、缓存 `blackengine-kiri-linux:local` 镜像和显式 `--kiri-include build/SDK/usr/include`，不自动拉取镜像或安装 SDK。Windows x64 可选宿主使用现有 `x86_64-w64-mingw32-gcc` 与系统 API；两端 Wang 游戏/监视器均使用官方编译器的 CWANG=0 构建。这些 C/Swift SDK 只属于显式构建的可选 OS 适配器，不是普通 Wang/BlackEngine 编译依赖。

| 模式 | Linux x64 | Windows x64 |
| --- | --- | --- |
| 已明确选择的标准手柄 | `--pad /dev/input/eventN` | `--pad 0..3` |
| 普通 HID / 自定义 v1 USB | `--hid VID PID` / `--usb VID PID` | 同左 |
| USB CDC | `--serial /dev/ttyACMN` | `--serial COMn` |
| BLE | `--list-ble` / `--ble BLUEZ_PATH` | `--list-ble` / `--ble SERVICE_PATH` |
| 无设备的软件输入 | `--stream` | 同左 |

震动继续默认关闭；只对已确认设备能力和协议显式使用 `--allow-rumble`。上述物理设备选择及驱动功能尚需对应环境实物验收。Linux ARM64 / Windows ARM64 的宿主尚未提供。

### 游戏接入与响应顺序

在宿主模式后传入 `-- /绝对路径/可信游戏 [参数...]`，用实现下方协议的 Wang 游戏代替监视器。既有游戏需要显式接入，旧版 Player 不会自动收到这些输入。

1. 导入 `src/Native.wang`，创建 `const link = Native.New(1500);` 和 `const inbox: Channel<string> = Channel.Create(64);`。用 `const reader = Native.Start(inbox);` 让独立读取任务持有 stdin。此例使用毫秒，外设须在 1500 ms 内刷新状态。
2. 在每帧模拟之前调用 `link.Pump(inbox, nowMs);`，只消费开始时已到达的记录。没有固定步时先保留按下沿。首步用 `link.pad.Frame(nowMs)`，其余补步用 `link.pad.held`。摇杆原值保存在 `axisX`、`axisY`。失焦时调用 `link.Focus(false)` 并刷新停止指令，后台继续 Pump 处理连接变化。回到前台先清空已排队的旧输入，再调用 `link.Focus(true)`。
3. 游戏事件调用 `link.Rumble(nowMs, low, high, durationMs, priority)`。双通道强度 0…255，时长 10…1000 ms、10 ms 一档，优先级 0…3。高优先级抢占，等优先级替换，显式停止用 `link.Rumble(nowMs, 0, 0, 0, 0)`。每次处理完输入后调用 `Native.WriteFeedback(link, nowMs)`，过期请求不会重新播放。
4. 传入同一单调时钟的毫秒数。游戏物理只接收固定步输入，回放时不读取系统时间。管道断开时清空状态。读取任务会在 EOF 后退出，避免在仍有输入的帧循环中阻塞等待它结束。接收诊断日志使用 stderr，stdout 留给反馈命令。

宿主发出的每条记录以 LF 结束。接收端接受 LF 或单个末尾 CRLF；跨块 CRLF 仍完整成帧。嵌入 CR、重复 CR 和其余非法记录整行拒绝，不会拼接成有效命令。`+ SESSION KIND 0|1` 建立连接并声明是否可写，`= SESSION HEX` 传递 v1 输入，`! SESSION` 表示输出失效但输入继续，`- SESSION` 表示断开。`.` 仅唤醒超时检查，不延长设备的有效期。系统手柄和普通 HID 在按键变化时立即上报，另以 250 ms 心跳维持长按。游戏输出格式为 `R SESSION LOW HIGH MS`。旧连接的反馈会被忽略。

### 测量

```sh
CWANG=0 wang run tools/be.wang -- test hardware native_hardware hardware_pipe
CWANG=0 wang run tools/be.wang -- hardware bench build/my-hardware-bench
```

[Throughput.wang](examples/Throughput.wang) 分别发送 50 万份重复报告和 50 万份变化报告。每 8 份采样一次按键，保留校验和以复核优化结果。[RoundTrip.wang](../../tests/hardware-contract/RoundTrip.wang) 是可选的测试端，把它与启用反馈的 `--stream` 宿主用双向管道相连，监视器的 stderr 单独收集。预热 20 次后测量 200 次按下到收到反馈命令的往返耗时。此数据包含进程调度与管道，不包含无线链路、显示器或马达。

## 接入设备

1. 为每个设备创建 `Controller.New(timeout)`，以宿主使用的同一计时单位指定失效间隔。游戏回放应使用固定输入 tick。接收真实通知时也可使用单调宿主时钟，并只把采样后的操作送入模拟。
2. 在连接前用 `Bind(slot, mask)` 设置映射。0 到 6 号槽默认为左、右、上、下、西、北、南，掩码依次为 1、2、4、8、16、32、64。0 解绑，组合掩码上限为 127。连接前可用 `Thresholds(enter, leave)` 设置摇杆阈值，要求 0 ≤ leave < enter ≤ 127。128 留给宿主显式重置。见[现有手柄约定](../../docs/player-gamepads.md)。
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

已在 Apple Silicon 上构建并本地签名验证原生宿主，使用模拟流验证通信及超时。2027-01-01 当前阶段通过官方 Wang 1.1.0 的全局 CLI 启动 `be`，由引擎现有精确发布校验选择 Wang 1.0.11 编译项目（`CWANG=0`）；基础硬件 5 项、NativeHardware 10 项、HardwarePipe 3 项分别在 VM 和原生后端通过。后续仅重新执行受到 CRLF 修正影响的 HardwarePipe 4 项，在两个后端全部通过（每端最终覆盖 19 项，未重跑无变化的前 15 项）。Apple Silicon 宿主重新构建、ad-hoc 签名校验及 `--status` 成功；Linux x64 使用缓存 Kiri 镜像编译，Windows x64 使用现有 MinGW 交叉编译，均通过产物架构检查。

三个最终宿主分别在 Apple Silicon 原生、Kiri Linux x64 和 Kiri 中的 Wine Windows x64 通过相同软件输入用例：跨块 CRLF 按下、嵌入 CR/重复 CR 的非法行拒绝、LF 松开，精确两次按键边沿、空 stdout、退出 0。上述 Kiri 软件输入见证不联网、不拉取镜像，顺序一 CPU 运行，结束后无残留测试 guest。此结果不是原生 Windows 实机验证、物理手柄、无线/USB 链路时延、马达震感、真实设备权限或全平台支持的证据。WinRT、任意 USB bulk、经典蓝牙串口以及 Windows/Linux ARM64 宿主未提供；现有 x64 BlueZ 和 Win32 Bluetooth GATT 适配器的真实设备测试仍待进行。
