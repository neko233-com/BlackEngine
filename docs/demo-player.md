# Demo2D、Demo3D 的 Windows 原生游戏

本页仅针对标准与 models 预设。选择 [2D](sprite-gameplay.md) 或 3D [GPU 实战预设](project-gameplay.md) 时 Play 走项目 Wang AOT + WGL，不走下面的 GDI 放大路径。

`Play` 从项目当前 Wang 源码构建并启动独立的 Win32 x64 游戏，不播放离线回放或截图。
`Replay` 是另一个入口；`assets/game.graph.json` 属于编辑器的引擎场景预览，不控制这两个游戏的玩法。

## 构建和操作

在 BlackEngine 根目录使用 pwsh 7.5+，将项目路径换成已有项目：

```powershell
$game = 'D:\Games\星尘'
pwsh -NoProfile -File ./tools/templates.ps1 -Action Build -Project $game
pwsh -NoProfile -File ./tools/templates.ps1 -Action Verify -Project $game
pwsh -NoProfile -File ./tools/templates.ps1 -Action Play -Project $game
```

- 产物为项目内的 `build/player/Game.exe`，Windows 10/11 x64 GUI 应用，不需要编辑器、Wang CLI、.NET、浏览器或网络。失败时不切换到 VM。
- WASD 或方向键移动，P 暂停，R 重开，Esc 退出。失焦和最小化会清空按键状态，不追赶后台时间。
- 2D 自动攻击；升级时按 1、2、3 选择。3D 使用 Q、E 环绕相机，靠近目标后按空格拾取。
- 项目根目录 `game.settings.json` 的修改在下次构建生效。标题 1–80 个 UTF-16 单元，不允许控制字符或全空白。调色板 0/1 分别是 2D 的 HOT/DAY 与 3D 的赛博都市/幻想森林。速度为 1–4 的整数倍，每次模拟仍固定推进 1/60 秒。

```json
{"format":"be.game/1","title":"星尘","palette":0,"speed":1,"width":1920,"height":1080}
```

两个尺寸可分别省略，默认 1920×1080，范围 240–8192 像素；交换宽高即为竖屏。
窗口按照目标客户区大小和当前桌面工作区等比适配，用户可拖动改变大小。Win32 使用每显示器 DPI 感知，GDI 直接在当前像素尺寸上进行最近邻缩放，不逐级拉伸、不裁剪、不插值混色。
新模板的内部光栅统一为 1920×1080 横屏。2D 保留 160×90 逻辑坐标，按 12 倍几何尺度绘制。3D 直接采用 16:9 投影。
自定义显示尺寸依然可用。其他比例包括竖屏会留边。

## 编译和运行时边界

构建需要 Wang CLI、与其匹配的 Wang AOT 运行时源码、Visual Studio MSVC x64 和 Windows SDK（见 [Windows Player](windows-player.md)）。
CLI 遵循 `tools/wang.ps1`，默认从相邻 Wang 仓库读取 `crates/wang-aot/src`，可设置 `WANG_EXE` 和 `WANG_AOT_SRC` 明确指定版本。只读取源码，不修改 Wang 仓库。仅对可信项目执行构建或运行操作。

有 `assets/icon.svg` 时，构建器通过 `tools/icon.ps1` 在临时目录将项目矢量图转为多尺寸 ICO，再嵌入 EXE 的图标资源 1。
需要 Node.js 22.15+，首次在引擎根目录执行 `npm ci --prefix tools/icons --ignore-scripts`。项目图标不存在时使用引擎内置的
`assets/branding/default/app.ico`；提供了不支持或损坏的 SVG 时拒绝构建，不覆盖已有 EXE。
`Verify` 比对嵌入的 16、32、48、256 像素 PNG 数据；窗口使用 Win32 读取同一个图标资源。

生成器在项目的临时构建目录复制 `src/`，按模板添加最小 Wang 入口。以
`build-bin --backend native --no-plugins` 生成 Cranelift 对象，再由 MSVC 将其与配套运行时及临时 Win32 接口链接为独立 PE。
2D 调用模板的 NewState / Step / ChooseUpgrade / AnimeRaster.Draw。3D 调用 InitialState / Step / ToAnimeScene / Anime3DRender。
3D 玩法请修改 `src/Demo3d.wang`，而不是离线回放入口。此路径针对这两套模板，不处理任意项目依赖、生命周期钩子或多线程游戏。

当前 Wang freestanding 的临时对象不会自动按帧回收。宿主在单线程中为常驻视图、前后两份模拟快照、单帧光栅数据分别复用 512、2+2、128 MiB 内存区域。每个 tick 必须返回完整、独立的新快照；不得保留上一 tick 的容器、可变对象或字符串引用，也不得将临时渲染数据保存进模拟。2D 适配器额外复制状态字符串。自定义模板需要遵守这些约束；运行时无法检测所有跨区引用。

## 验证内容

`Verify` 启动真正的游戏 EXE，通过隐藏窗口的按键、焦点消息验证移动、暂停、失焦、重开、退出和调色板切换。
2D 还将模板 BotInput 转成键盘消息，触发升级并选择第一个选项；3D 实际拾取并环绕。输出到项目 `build/player/`：
`verify.json` 记录 EXE 摘要、帧摘要与耗时；`display.png` 为目标尺寸 GDI 输出；`start.png`、`move.png`、`action.png` 等为 Wang 内部光栅读回。
验证要求有效画面且检查视口内每个显示颜色均来自源帧。仅在需要回读时生成 PNG，Play 不读写这些图片。
这是隐藏窗口实测，不是物理显示器刷新率、硬件 GPU 基准或人工游玩测试。

旧版 Windows 宿主对 1920×1080 显示输出的历史结果为 2D 得分 146、3D 得分 1；另测 3D 1080×1920、调色板 1、速度 3，拾取得分 1。
本轮 macOS 只验证了两套 Wang 适配器写入 2073600 个像素。新版 Windows EXE、GDI、内存峰值和键鼠路径未验证。
验证夹具按原始玩法检查移动、升级和拾取；若主动改了目标位置、升级条件或输入协议，需要同步更新验证。
