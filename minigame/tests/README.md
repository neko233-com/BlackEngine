# 微信、抖音小游戏运行时复验

在引擎仓使用 pwsh 7.5+ 和 Node 22.15+。以下测试只面向自建、可信、未修改玩法的 Demo2D GPU 项目。先由 `tools/mini-game.ps1` 各导出一个包，记录输出的 `output` 目录。示例中 `$wxDir` 和 `$ttDir` 分别指两个目录。

```powershell
node --test minigame/tests/runtime.test.mjs
node --test minigame/tests/*.test.mjs
pwsh -NoProfile -File tools/test-mini-game.ps1
node minigame/tests/verify-package.mjs $wxDir wechat --webgpu
node minigame/tests/verify-package.mjs $ttDir douyin --webgpu
node minigame/tests/verify-package.mjs $wxDir wechat --webgl2 "$pwd/build/wx-$([guid]::NewGuid()).png"
```

- `node --test minigame/tests/*.test.mjs` 覆盖设置/导出/SmartPack 计划/运行时全部单测；`hot-update.test.mjs` 会先用 `assemble` 生成真实微信导出并带远端资源，再起本地 HTTP 服务验收首启 503 重试、缓存命中、断网重启 0 下载（清单下载失败回退本地缓存）、新版清单 + HD 资源 CDN 热更新（SHA-256 校验、未变资源缓存命中）、篡改资源被校验拒绝和空缓存离线失败。也可对已有导出包执行 `node minigame/tests/verify-hot-update.mjs <exportDir>`。
- 第一条为负例和交互单测，包含故障清理、丢失触点、升级只触发一次、翻转和旋转。测试替身不代表已运行 Wang 游戏。
- 第二条在全新示例工程导出微信横屏（缺省 / 开启后处理）和抖音竖屏（关闭 / 开启后处理），检查包及模拟宿主的绘制顺序、裁剪范围和提交次数。另测无效配置和发布前配置变动被拒绝。结果写在 `build/mini-games/<本次 ID>/results.json`；`expected` 是模拟宿主的行为参考，不含硬件读回。
- 后三条从默认导出包的 `game.js` 开始加载真实编译产物，在没有 DOM、Node 模块或 WebAssembly 的 JS 环境中替代 wx/tt。依次检查首帧、向右拖动、隐藏和返回、窗口变化、右上角重置按钮、音频请求与关闭。它们需要模板的 2 号音效和初始坐标 x=64；自定义项目需用自身断言。该测试会执行本地包，并非安全沙箱。
- `--webgl2` 需要 playwright-core 和 Chromium。使用微信 `auto` 包模拟 WebGPU 适配器不可用，验证同一画布回退至 WebGL2。在 SwiftShader 上读取 PNG 与 RGBA 两条图集路径的像素，最后一个可选参数指定保存首帧的新文件。此项仅验证浏览器软件渲染。
- `--webgpu` 还需要可解析的 `playwright-core` 和 Edge。在无头浏览器的硬件 WebGPU 上执行包内入口、玩法和渲染器。分别用 PNG 和 RGBA8 校验首帧、移动、恢复、旋屏及重置的像素读回。浏览器只是测试工具，不在小游戏包内。未指定此参数就没有像素证据。仅从这些结果不能断言手机实际帧率、音频可听或硬件加速。

## 真机验收（另做）

分别用两个官方开发者工具导入包目录，以小游戏模式运行并预览。记录设备、系统、工具及基础库版本、项目路径、包摘要和控制台错误。按屏幕逻辑坐标操作，每一步截图并读取 `GameGlobal.BlackEngine.stats()`：

1. `viewport` 为实际游戏矩形，`pose[0]` 是模拟步数，`pose[4]` 是横坐标。黑边内按下不应移动，画面内拖动超过 8 个逻辑像素应移动；检查方向和释放。顶部偏右（横向 ≥86%，纵向 ≤14%）重开。升级时点击画面左、中、右三分区选卡。
2. 切后台时停止帧回调和音效，返回时不补算后台时间；在不支持窗口变化通知的设备上，重新显示时重算尺寸。对照重置前后的角色、步数、`audio.requested`、实际声音和截图。音频计数表示请求次数，不代表设备成功出声。
3. 只验证一个屏幕 Canvas、一个 Wang 会话。图集需为 512×512，最多 1024 个精灵。微信默认模式在 WebGPU 启动失败时应记录 `fallbackReason` 并尝试 WebGL2。用 `-GraphicsBackend webgl2` 对照首帧和交互。抖音仅支持 WebGPU。无可用后端、错误图集、帧 ABI 失败或上下文丢失时应明确报错。当前不支持图形上下文自动恢复、3D 或粒子通道；远程资源已支持下载重试、缓存、断网离线加载、版本清单与 SHA-256 校验/CDN 热更新（真机 CDN 往返仍未实机验证）。
4. 比较同一项目关闭和开启 `assets/post.json` 的两次导出。关闭时 `gpu.postDraws` 为 0，开启后与 `gpu.draws` 同步增加。检查 HUD 和主画面一起调色，横竖屏以及后台恢复后的黑边保持纯黑。

平台接口参考：[微信小游戏官方 API 类型库](https://github.com/wechat-miniprogram/minigame-api-typings)、[抖音小游戏开发指南](https://developer.open-douyin.com/docs/resource/zh-CN/mini-game/develop/guide/dev-guide/bytedance-mini-game)、[抖音图片对象](https://developer.open-douyin.com/docs/resource/zh-CN/mini-game/develop/api/javascript-api/drawing/picture/tt-create-image)、[抖音 JS API](https://developer.open-douyin.com/docs/resource/zh-CN/mini-game/develop/api/javascript-api/overview)。


## 首段启动资源与输入的本地合成回归

已有运行时和测试 host 的两个追加用例，不生成/执行真实平台包。Node v26.15.1 本地实际 2/2（无失败/跳过），用例仅通过受控的 mock 下载回调和既有假图形 host：

```text
node --test --test-name-pattern="^startup footprint mock:" minigame/tests/runtime.test.mjs
```

- 选中 raw RGBA atlas 的下载未完成时，不初始化游戏、不产生游戏帧/绘制，先前触摸不保留；完成必需 atlas 回调后，首帧及首次普通选择触摸的 bit16 进入已有 `_BEGameFrame` mock，第二帧可绘制，音频下载仍未完成，未请求可选 HD。再完成该音频并关闭，检查清理。
- 无文件系统接口时选中 PNG atlas；必需下载未完成仍无游戏帧，既有两次失败回调后拒绝启动，无游戏实例/游戏帧/绘制；检查清理。

本次仅执行上述两个命名测试；62ms 是小型本地测试运行器时间，不是启动时间、FPS 或真实设备指标。没有真实网络、GPU、平台提交/运行、实际可玩包体积、真实游戏体验或粒子 ABI 宣称。冻结 runtime、host 和依赖源码共 12 路径；实际回执 SHA256 `4b833578869d761136d4c73afb6c814fdf58cae9941f76595419c62b35b0ff15`。
