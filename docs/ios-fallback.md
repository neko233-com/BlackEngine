# iOS 玩家图形回退

iOS 启动时先创建 Metal 设备和渲染管线。只有初始化阶段的 `PlayerError.metal` 才会启动随包的本地 Web 玩家。Web 玩家从 [graphics.mjs](../web/graphics.mjs) 选择 WebGPU，适配器、设备或画布不可用时再尝试 WebGL2。场景、材质数据、签名、游戏 ABI、缺少着色器函数等错误仍显示启动错误。运行中断不自动重开游戏。

## 构建选择

`tools/player.ps1 ios` 默认沿用 `tools/pack-ios.ps1` 的 `-WebFallback Auto`。直接调用底层脚本可选下列模式。

| 模式 | 行为 |
|---|---|
| Auto | 已烘焙 BE2、无签名更新且具备 Web 工具链时生成本地回退目录。其他项目保留 Metal 并打印原因。 |
| Required | 前置条件不足时终止源码导出，保留旧产物。 |
| Off | 只用 Metal，归档检查拒绝 WebKit 依赖和网页资源。 |

Web 构建使用本机 Node.js。带 Wang 玩法的项目还需本机 Emscripten，沿用 `web/compile-game.ps1` 的查找逻辑。构建过程中遇到 Web 编译或资源验证错误会直接终止。Web 玩家使用同一份已校验场景、图集、音频和玩法入口，启用后会增加体积与编译时间。

本地 Web 玩家通过独立的 WebKit 会话加载，服务器只绑定 IPv4 回环地址和系统分配的临时端口。每次生成独立路径，主导航只允许本次首页。页面只读取随包文件，无原生脚本桥。场景断开时关闭监听和连接。Web 与原生更新通道无法共享防回滚状态，因此带更新地址或公钥的项目保留原生通道。

## 增量验证

在仓库根目录执行 `pwsh -NoProfile -File tools/ios/test-fallback.ps1`。该测试用单个三角形检查本地 Web 资源、场景哈希和选择策略，不创建安装包。

在 macOS 的源码导出目录运行仓库中的 `tools/ios/check-sources.ps1`，按实际功能传入 `-Particles` 和 `-Post`，脚本按源码自动识别 Web 回退。用 Xcode 单独验证原生正常启动、调试时模拟设备创建失败、WebGPU 不可用时 WebGL2 出帧，以及篡改场景后保持错误。检查断开场景后回环端口关闭。源码检查、浏览器像素检查、签名归档和 iOS 真机结果分别记录。
