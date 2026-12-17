# GPU 游戏工程的手柄输入

[2D 生存竞技场](sprite-gameplay.md)和 [3D 浮空遗迹](project-gameplay.md)使用同一套 8 位输入。先按[工程工作流](projects.md)创建 `-ScenePreset gameplay` 工程，用 `tools/player.ps1 <target> -Project <工程目录>` 构建。单独打包 `-Graph` 只有场景数据，不会自动获得游戏控制。

## 操作

| 标准布局 | 位值 | 2D | 3D |
|---|---:|---|---|
| 左摇杆或十字键：左、右、上、下 | 1、2、4、8 | 移动 | 移动 |
| 西键 X 或左肩 LB / L1 | 16 | 升级选项 1 | 左环绕 |
| 北键 Y 或右肩 RB / R1 | 32 | 升级选项 2 | 右环绕 |
| 南键 A | 64 | 升级选项 3 | 拾取 |
| 同一手柄 Start + Back / Select 同时按住 | 128 | 重置 | 重置 |

这里的南、西、北指按键位置，实际印字可能不同。单按 Start 或 Back 不重置；Android 的 Select 指手柄选择键，不是系统返回键。手柄重置和 2D 升级只响应按下沿，长按不会连续重置或自动选下一次升级；其余手柄控制按住有效。

## 按工程改键

在游戏工程根目录（与 `game.settings.json` 同级）放置可选的 [gamepad.settings.json](../examples/gamepad/gamepad.settings.json)。例如，把拾取从南键换到东键、两侧扳机用于环绕，保留原来肩键：

```json
{
  "format": "be.gamepad/1",
  "south": 0,
  "east": 64,
  "lt": 16,
  "rt": 32
}
```

| 字段（按打包顺序） | 物理输入 | 默认掩码 |
|---|---|---|
| left, right, up, down | 十字键与左摇杆共用 | 1, 2, 4, 8 |
| south, east, west, north | 面键，按物理位置 | 64, 0, 16, 32 |
| lb, rb | 肩键 | 16, 32 |
| lt, rt | 扳机 | 0, 0 |
| ls, rs | 摇杆按压 | 0, 0 |
| aimLeft, aimRight, aimUp, aimDown | 右摇杆方向，不是连续瞄准量 | 0, 0, 0, 0 |

- 限 4096 字节的 UTF-8 普通文件，字段区分大小写。只接受 0…127 的十进制整数字面量，0 解除绑定，缺失沿用默认。可用位或组合，如 18 = 右移 + 动作 1。128 保留给同柄重置组合键。重复字段、拼写错误、链接、非法数字会中止构建。
- 只改变手柄。宿主先采样物理输入，再映射到动作位，最后合并键盘/触控。摇杆与模拟扳机独立进入和退出死区。同柄两个键绑定同一位，松开其中一个不会取消另一个。Android 按设备记下按下沿再合并；桌面和 Apple 保留当前有效手柄，Web 取首个标准手柄。没有按手柄拆分玩家。
- 变更后停止所有预览席位并重新构建。映射固化到宿主，不随资源包或 Wang 模块热更。Windows 和 Web 预览重新编译游戏代码时会拒绝沿用已改变映射的会话；Android 比较工程 A/B 的有效映射必须一致。默认工程不生成此文件。Editor 的 Project 根目录允许选中该文件，Enter 或双击才预览。
- Apple 采样 [右摇杆](https://developer.apple.com/documentation/gamecontroller/gcextendedgamepad/rightthumbstick)、[模拟扳机](https://developer.apple.com/documentation/gamecontroller/gcextendedgamepad/righttrigger) 和可选的 [LS](https://developer.apple.com/documentation/gamecontroller/gcextendedgamepad/leftthumbstickbutton)、[RS](https://developer.apple.com/documentation/gamecontroller/gcextendedgamepad/rightthumbstickbutton)。缺少按压键时该槽不激活。

## 交给 Wang 的契约

- `frame(session, ticks, keys)` 保持原有 ABI。宿主以 60 Hz 固定步推进，单次 `ticks` 为 0…8，`keys` 为 0…255。方向和动作、键盘和触控等已有来源按位或。例如左下为 9；相反方向可同时置位，交给玩法解释。
- 左摇杆每根轴按**有符号方向**分别判断：幅值达到 0.35 时激活，回到 0.25 或更低时释放，中间保持原状态。十字键不会让死区中的摇杆误激活。零步渲染不消费已经采到的短按；若按键已松开而下帧要补多步，只把短按交给第一步，其余步仅传仍按住的输入。轮询间隙内从未采到的按压无法恢复。
- 失焦清理手柄状态和待处理短按。设备掉线只移除其输入，不抹掉仍有效的键盘等来源。掩码不含设备 ID、模拟幅度或原始事件顺序；不提供多人分配、震动、Steam Input 或自动重映射。
- [可选项目框架](project-framework.md)提供 `fw.InputMaskSwap`、`fw.InputMaskBind` 和 `fw.InputMaskFrame`，见框架仓库 `docs/input.md`。它只处理已采样的输入，不是默认模板或引擎依赖。玩家打包支持明确安装到项目的 fw 源码副本，不转发任意外部依赖。

## 复验与证据

以下命令从 BlackEngine 根目录运行，依赖已准备的官方模板、Wang release CLI 和对应平台工具链。目录 ID 是本机本轮样本，不是仓库内固定测试数据。**三个平台都使用合成手柄输入，未验证物理手柄。**

先跑 `pwsh -NoProfile -File tools/test-gamepad-map.ps1 -Projects`。本轮 70 项契约检查覆盖全部 18 槽、链接、重名、无效掩码、四端拒绝非法项目、Android 对比冲突。平台探针各自采用有区分度的布局，不要求与上方示例相同。

### Windows x64

[XInput 适配器](../tools/windows/emit-gamepad.ps1)只从系统目录加载 XInput，保留可用的活动槽位，断开后重新选择。游戏 HWND 和所在顶层窗口须分别具有焦点、前台权限。嵌入式窗口继续渲染不代表仍接收手柄。

```powershell
pwsh -NoProfile -File tools/windows/test-gamepads.ps1
pwsh -NoProfile -File tools/windows/test-gamepads.ps1 -Binding custom -GraphicsBackend d3d12 -Package
pwsh -NoProfile -File tools/windows/test-gamepads.ps1 -Binding custom -Direct
```

脚本为每种配置新建临时项目，运行原生预览或打包版的 `--verify`，核对加载的 XInput 模块。测试输入是模拟的原始 XInput 按钮、轴、槽位和前台状态，验证断线、窗口切换、按键合并、短按与重置；没有安装设备驱动或给桌面发送按键。RTX 5070 Ti 上实际 WGL / D3D12 回读，详情在 `build/graph-preview/<ID>/proof/` 的 `gamepads.json`、`renderer.txt` 与 PNG。

| 模板 | ID | 输入断言 / 回读 | 结果 |
|---|---|---:|---|
| 2D 默认 | `f98ffadc2acf43329400e4aba3029a71` | 37 / 93 | WGL 预览 |
| 3D 默认 | `bc4fbf02eb8d49b3a59daac31fb5ca48` | 39 / 89 | D3D12 直接构建 |
| 2D 自定义 | `ca696005c86f4b7283205cd271f4317d` | 36 / 74 | D3D12 MSI 解包核对 |
| 3D 自定义 | `a10b0629e4e74f6fba77abbd08c857cf` | 36 / 74 | D3D12 MSI 解包核对 |

另用示例文件创建独立 3D 工程，D3D12 MSI 实装运行 75 次读回，卸载临时应用，证据在 `build/windows/projects/com.neko233.games.g63ebcf35e179410894cba27c/1.0.0-1/installed`。实装探针验证渲染、资源切换和回滚；改键行为由上表的合成输入验证，不能据此认定有实体手柄。Windows 热更探针在映射改变时拒绝发布 DLL，恢复默认后通过 28 次读回（`build/graph-preview/b921c38d0e9346a78681af16efda0f42/proof`）。

### Android / MuMu

[PlayerActivity](../tools/android/PlayerActivity.java)接收按键、摇杆和方向帽事件；[PlayerInput](../tools/android/PlayerInput.java)按设备记录、合并后交给游戏。先启动目标 MuMu 实例。以下测试会构建、安装独立临时包并在结束时卸载，不是生产游戏升级。

```powershell
pwsh -NoProfile -File tools/android/test-gamepad.ps1
pwsh -NoProfile -File tools/android/verify-mumu-gamepad.ps1 -Profile demo2d -Instance 0
pwsh -NoProfile -File tools/android/verify-mumu-gamepad.ps1 -Profile demo3d -Instance 0
pwsh -NoProfile -File tools/android/verify-mumu-gamepad.ps1 -Profile demo2d -Instance 0 -Custom
pwsh -NoProfile -File tools/android/verify-mumu-gamepad.ps1 -Profile demo3d -Instance 0 -Custom
```

JVM 120 个快照，包括方向键上和左上叠按、松开左上保留上。MuMu x86_64 实际运行 APK，以 ADB 的 gamepad、joystick 输入源发送合成事件，核对包哈希并卸载。默认掩码序列 `2,0,64,0,16,0,32,0,128,0,8,9,8,0`，自定义 `2,0,64,0,16,0,32,0,24,0,128,0,10,11,10,0`。斜向独立释放修正后复验自定义 3D，左上手柄输出 6、键盘 5。右摇杆和模拟扳机仅 JVM 验证。日志、截图和 GLES 回读见 `build/android-gamepads/<ID>/<模板>/`。

| 模板 | ID | PID |
|---|---|---:|
| demo2d 默认 | `700cecefec044bd882806f9b1baa4d53` | 12404 |
| demo3d 默认 | `0e69abc92c344bb284e37c5f165948e4` | 11968 |
| demo2d 自定义 | `a498b12f53874fad9f259d2f2d58d4ab` | 11443 |
| demo3d 自定义 | `abc8aed9ea1c4a6ebb3e22653d37d809` | 13158 |

### WebGPU / Edge

[Web 宿主](../web/game.mjs)在前台帧轮询 Gamepad API，仅使用浏览器返回的首个已连接且 `mapping === "standard"` 的手柄。浏览器可能要求先操作手柄才暴露设备。页面权限禁止访问、接口不存在或只有非标准映射时，键盘和触控仍可用。

```powershell
node --test web/gamepads.test.mjs
pwsh -NoProfile -File web/test-gamepads.ps1
```

第二条需要可加载的 `playwright-core`、Edge、硬件 WebGPU 和 Web 构建工具链。它创建并加载四份独立项目包，不用工作区源码替代包内模块。

手柄 Node 用例 6/6。本机 Edge 非 fallback NVIDIA Blackwell 适配器使用真实 Wang 模块、WebGPU 和键盘，手柄输入由模拟 Gamepad API 提供。默认 2D / 3D 各 18 / 26 个检查点，自定义 23 / 33 个。覆盖禁用、反向移动、阈值、扳机、摇杆按压、短按、断线、失焦和重置。记录在 `build/web/gamepads-f402d112f2f54a26b322ee17df4d5995/{packed,custom}/evidence/`。检查点数不是帧率。

### iOS / GameController

[AppleGamepad.swift](../tools/ios/AppleGamepad.swift) 在前台且持有键盘焦点的 UIKit 窗口内轮询 [GCController.controllers()](https://developer.apple.com/documentation/gamecontroller/gccontroller/controllers())。沿用仍连接的首个 [GCExtendedGamepad](https://developer.apple.com/documentation/gamecontroller/gcextendedgamepad)，断开时清除该手柄的按住状态和短按，不清除触控。左摇杆 Y 正向为上。重置仅使用同一手柄的 Menu + [Options](https://developer.apple.com/documentation/gamecontroller/gcextendedgamepad/buttonoptions)，无 Options 的型号可用触屏重置。不是虚拟手柄，也不要求手柄才能启动。失去窗口焦点、切后台、场景断开时清除输入；不恢复轮询间隙内从未采到的短按。

[PadState.swift](../tools/ios/PadState.swift) 在模拟步为零时保留已采样短按。补步时如首步与后续输入不同，就拆成两次 `BEGameFrame`，沿用当前 Wang 会话和 8 位协议。项目导出包含 GameController.framework 链接设置和 [ExtendedGamepad 声明](https://developer.apple.com/documentation/bundleresources/information-property-list/gcsupportedgamecontrollers)。单独打包数据图不启用游戏输入。

```powershell
pwsh -NoProfile -File tools/ios/test-gamepads.ps1
pwsh -NoProfile -File tools/ios/test-gamepads.ps1 -Custom
pwsh -NoProfile -File tools/test-apple-bridge.ps1 -Sprites
pwsh -NoProfile -File tools/test-apple-bridge.ps1 -Game
```

前两条分别核验默认与示例映射下两个模板的源码导出，或传 `-Demo2D <zip> -Demo3D <zip>` 检查已有导出；安装了 swiftc 时还编译运行 [GamepadProbe.swift](../tools/ios/GamepadProbe.swift)（40 个输入快照及首步失败中断）。传 `-RequireSwift` 可禁止跳过此项。探针位于 Player 目录外，导出中的 `archive.ps1` 在 Mac 归档前运行它，归档后检查实际 framework 和 plist。后两条仅在 Windows 用 MSVC 执行导出的 Wang C ABI，不能验证 Swift 或 Metal。

四份 ZIP 的代码哈希、生成的 18 个绑定、目标依赖和游戏 ABI 通过。默认和示例报告在 `build/ios-gamepads/` 下的 `2f9666df03b140fc926e03172c7e495e` 与 `3d34d23d0f624d26bb52f51a36cc73a9`。MSVC 另验两份导出的 Wang C ABI，位于 `build/apple-bridge/`：2D `ead8365ca36e4314aa1778611dece4e2`，3D `7b2cdd01a2c94ff9b51c55705aa7a779`。本机无 swiftc、Xcode 和 Apple 设备，**未执行 Swift 快照、签名归档、安装、Metal 或实体手柄测试**。

### 待验证

Apple 真机需分别启动 2D/3D 项目，验证触控与手柄同时移动、短按后补步、长按不重复选卡或重置、拔插和切换前后台。所有平台仍需用物理手柄验证连接、拔插、焦点切换和不同型号的映射。模拟输入和模拟器运行不能替代上述实测。
