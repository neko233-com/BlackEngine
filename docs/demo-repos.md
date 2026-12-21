# 演示仓库拉取与平台验证

`tools/demo-repos.ps1` 统一克隆/更新 `neko233-com` 下的公开 BlackEngine demo 仓库，按仓库类型执行源码检查，并把单工程多平台演示导出到抖音/微信小游戏、Android 与 iOS 源包。默认根目录是 BlackEngine 的父目录（与本机 `../wang`、`../BlackEngine` 同级）。

## 演示仓库

| 仓库 | 类型 | 用途/平台 |
| --- | --- | --- |
| `BlackEngine-Demo2D` | 纯 Wang | 确定性 2D cel 渲染离线软件光栅演示 |
| `BlackEngine-Demo3D` | 纯 Wang | 确定性 3D 二次元渲染离线软件光栅演示 |
| `BlackEngine-demo-NetSync` | 纯 Wang | 固定 tick、本地服务端模型的联机同步演示 |
| `BlackEngine-demo-MiniGame-WX` | 纯 Wang | 历史微信小游戏打包演示 |
| `BlackEngine-demo-ios` | BlackEngine 工程 | **单工程多平台**：同一项目导出微信小游戏、抖音小游戏、Android APK/AAB、iOS 源码包 |

`BlackEngine-demo-ios` 使用 `demo2d` gameplay 工程（`src/gameplay.wang` + `assets/main.scene`，竖屏 750x1624）；不再为 iOS 单独复制一份工程。iOS 导出结果是 `BlackEngine-iOS.zip` 源码包（`wang-embed` 解释执行 `gameplay.wanglib` + Swift/Metal Player + 完整 HUD/安全区）；可用 `tools/ios/build-sim.ps1` 构建模拟器 `.app`，或用 `tools/ios/build-ipa.ps1` 构建未签名 arm64 IPA（真机安装需 Apple 签名身份与描述文件）。当前本机验证了 iPhone 17 Pro（iOS 26.1）模拟器运行与未签名 IPA 产出，模拟器测试只能安装 `.app`，不安装 `.ipa`。

## 命令

在 BlackEngine 根目录执行：

```powershell
# 列出仓库与本机是否已拉取
pwsh -NoProfile -File tools/demo-repos.ps1 -Action List

# 克隆缺失仓库 / 对已有仓库 git pull --ff-only（默认动作）
pwsh -NoProfile -File tools/demo-repos.ps1 -Action Pull

# 只同步某一个或多个仓库
pwsh -NoProfile -File tools/demo-repos.ps1 -Action Pull -Repos BlackEngine-demo-ios

# 源码检查；加 -Test 跑各纯 Wang 仓库的 tests/*.test.wang
pwsh -NoProfile -File tools/demo-repos.ps1 -Action Check -Test
pwsh -NoProfile -File tools/demo-repos.ps1 -Action Check -Test -Native

# 单工程导出四端（默认全部平台，也可 -Platforms wechat,douyin,android,ios）
pwsh -NoProfile -File tools/demo-repos.ps1 -Action Export -Repos BlackEngine-demo-ios
```

### 参数

| 参数 | 说明 |
| --- | --- |
| `-Action` | `List` / `Pull`（默认）/ `Check` / `Export` |
| `-Root` | demo 仓库父目录，默认 BlackEngine 的父目录 |
| `-Repos` | 仓库名白名单，例如 `BlackEngine-demo-ios`；未知名称直接报错 |
| `-Platforms` | `Export` 用，`wechat,douyin,android,ios` 的子集 |
| `-Wang` | Wang CLI 路径；默认 `WANG_EXE`、`../wang/target/release|debug/wang`、`PATH` |
| `-Test` | `Check` 时额外运行各纯 Wang 仓库测试 |
| `-Native` | 配合 `-Test` 使用 `--native` |

> [Demo2D](https://github.com/neko233-com/BlackEngine-Demo2D/tree/a40f763) 与 [Demo3D](https://github.com/neko233-com/BlackEngine-Demo3D/tree/f649377) 已在 macOS 验证当前 Wang 的 VM、native 测试与 AOT 出图。分别按独立仓 README 复现。NetSync 和 MiniGame-WX 未在本轮复验。四端平台验证仍以 `BlackEngine-demo-ios` 为准。

[CardBattle 手牌](https://github.com/neko233-com/BlackEngine-template-CardBattle/blob/76c30cd/Hand.md) 在独立仓运行。上述三个演示自带软件绘制。若要区分镜头、采样与插图的影响，另跑[引擎 CPU 对照样例](../examples/card-lighting/README.md)。

### 行为与产物

- `Pull`：缺失则 `git clone`，已存在则 `git pull --ff-only --prune`；目录存在但不是 Git 仓库时直接报错，不覆盖用户文件。
- `Check`：纯 Wang 仓库跑 `wang check src/main.wang`；`BlackEngine-demo-ios` 走 `tools/templates.ps1 -Action Check -Project`，校验工程清单、资源图和 `src/main.wang` + `src/gameplay.wang`。
- `Export`：每个平台输出到 demo 仓库的 `build/export/<platform>-<时间戳>/`，逐项汇报 `SizeMB` 与输出路径，任一平台失败则汇总后以非零退出。
- 小游戏导出走 `tools/mini-game.ps1`；Android/iOS 走 `tools/player.ps1`，默认 `dist/projects/<applicationId>/<target>/`。平台工具需要 `pwsh 7.5+`、Wang CLI、Node 22+；小游戏还需要 Emscripten，Android 需要 NDK/JDK/SDK。
- 导出只生成本地包，不登录、不上传、不提交商店；小游戏 IDE、Android 模拟器/真机、iOS 模拟器验收使用 `.app`（不是 `.ipa`），真机 IPA 需独立签名后另验。iOS 构建需先为 `wang-embed` 编译 `aarch64-apple-ios-sim` / `aarch64-apple-ios` 静态库，并通过 `tools/ios/build-sim.ps1` 或 `tools/ios/build-ipa.ps1` 承接。未配置 AppID 时小游戏导出为 `localOnly`，不要向仓库写入密钥或令牌。
