# 图标与画面尺寸

## 一张图生成应用图标

项目里编辑 assets/icon.svg，模板的原生游戏构建会读取它。通用 Player 显式传 `-IconSvg`，省略则使用引擎预制品牌图。首次安装锁定的构建期渲染器后可离线工作；原生玩家及 wang-gui 不引入 Node、resvg 或浏览器。

```powershell
npm ci --prefix tools/icons --ignore-scripts
pwsh -NoProfile -File tools/icon.ps1 -Svg assets/branding/app.svg -OutDir build/icons
pwsh -NoProfile -File tools/test-icons.ps1
pwsh -NoProfile -File tools/player.ps1 windows -Graph assets/behavior.graph.json -IconSvg assets/branding/app.svg -VerifyInstall
pwsh -NoProfile -File tools/player.ps1 android -Graph assets/behavior.graph.json -IconSvg assets/branding/app.svg -VerifyInstall
```

要求 pwsh 7.5+、Node 22.15+。SVG 限 256 KiB、2048 个元素、方形、非全透明，保留 SVG 命名空间。支持 path、矩形、圆、椭圆、线、多边形、组、局部渐变和基本表现属性。仅允许本地 url(#id)；不支持文字、CSS、脚本、事件、图片、DTD 或外链。先将文字转曲。输入验证后渲染 XML 快照，生成完成后换入专用输出目录；不要混放其他文件。更换引擎默认图时用同一命令指定 `-OutDir assets/branding/default`，同时提交源 SVG、图集和 icons.json。图标属应用包，非运行时热更资源。

| 目标 | 使用的产物 |
|---|---|
| 通用 | icon-16/24/32/48/64/72/96/128/144/192/256/512/1024.png 和 SHA-256 清单。icon-512.png 可作项目 logo。 |
| Windows | app.ico 内含 11 个 PNG 尺寸；EXE 资源、窗口、MSI 注册的应用图标、开始菜单快捷方式。资源管理器中 .msi 文件本身的外观由系统关联决定。 |
| Android | mipmap 五档 48/72/96/144/192，launcher 与 roundIcon 使用同一资源。尚非分层 adaptive icon。 |
| iOS | apple-1024.png（无 alpha，透明区深色填充）写入 Assets.xcassets，配置 AppIcon。仅验证导出。 |
| Web | app-icon.png 为 192 像素 favicon。 |

## 屏幕与清晰度

```powershell
pwsh -NoProfile -File tools/player.ps1 windows -Width 2560 -Height 1440
pwsh -NoProfile -File tools/player.ps1 android -Portrait
pwsh -NoProfile -File tools/player.ps1 ios -Device iphone-17-pro -Portrait -OutDir build/portrait/ios
pwsh -NoProfile -File tools/player.ps1 web -Graph assets/behavior.graph.json -Device iphone-17-pro -Portrait -OutDir build/portrait/web
node web/verify-display.mjs dist/web build/portrait/web build/display
```

最后一条要求已构建默认横屏 behavior 图到 dist/web，并装好 Edge 和 playwright-core，见 [浏览器验证](webgpu-web-validation.md)。`-Width` / `-Height` 为 240–8192 的整数；默认 1920×1080。自定义尺寸按传入顺序，`-Device` 按长边×短边取值且不能与自定义尺寸混用；`-Portrait` 使短边作为宽。Editor 在项目的 assets/devices.json 搜索并写入 game.settings.json；通用打包器读取引擎 templates/devices.json。

- Windows 玩家按工作区等比缩小初始客户区，按实际客户区像素绘制，不放大验证专用的 320×180 读回。Web 按设计比例、可视区和 DPR 创建颜色与深度缓冲，受 GPU 上限与 8192 像素上限约束。
- Android 和 iOS 使用方向配置和系统提供的原生绘制表面，不强制改变设备屏幕分辨率。设备档只模拟像素尺寸和方向，**不模拟操作系统、DPI、刘海、折痕、安全区或设备性能**。
- [原生模板游戏](demo-player.md)是单独路径：新建 2D 和 3D 工程的默认输出均为 1920×1080 横屏。2D 在目标画布重绘几何，3D 按 16:9 投影。保留用户指定的显示尺寸。游戏界面默认读取系统 UI 语言。

设备表覆盖 2022–2026 年的 66 个手机和平板档位；年份按所选市场上市年，地区和型号之间可能不同。核对来源：[Apple 设备屏幕汇总](https://iosref.com/res)、[iPhone Pro](https://support.apple.com/en-euro/148590)、[iPad Pro](https://support.apple.com/en-ie/119891)、[Samsung 手机](https://www.samsung.com/uk/mobile-phone-buying-guide/best-phone-display/)、[S 系列](https://www.samsung.com/uk/mobile-phone-buying-guide/introducing-samsung-galaxy-s26/)、[Galaxy Tab](https://www.samsung.com/us/tablets/compare/)、[Xiaomi 15](https://www.mi.com/global/product/xiaomi-15/specs/)、[Xiaomi 17](https://www.mi.com/uk/product/xiaomi-17/specs/)、[Pad 7](https://www.mi.com/global/product/xiaomi-pad-7/specs/)、[Pad 8](https://www.mi.com/global/product/xiaomi-pad-8/specs/)。

## 2026-12-12 本机验证

以下哈希对应图标与分辨率验收时的行为示例构建，后续模型构建见[静态模型验收](static-models.md)。

- Windows x64 MSI SHA-256 `7F96BEE15C977FD509E406A10D99E0B3C5058F146158D54CAD2980E24B9F0201`。已安装，核对文件、快捷方式目标及图标与 Windows Installer ProductIcon 的哈希；提取 EXE 图标至 build/windows/installed/app.png。WGL 行为读回通过。
- MuMu Android 15 x86_64 安装包 SHA-256 `904541C36D3ACA1FEE19897047FC0876665709DD0AEE25A9221193474B418FA7` 与设备安装文件一致。二进制清单横屏为 6，独立竖屏构建为 7；两包都有五种尺寸，编译时逐档校验图标字节。仅默认横屏包在 MuMu 实装，未验证 ARM 真机。
- WebGPU Edge，DPR 2：428×926 视口横屏 856×482、竖屏 852×1852；1280×720 视口分别 2560×1440、662×1440。两种方向都加载了 192px 图标与 32 个三角形。iOS 仅检查配置、图标清单及 PNG 哈希。
- 通用 Player 的两层 BTX2 与 BAK1 在安装版 EXE、分发 EXE、APK、Web 和 iOS 源包中逐字节一致。行为热重载见 [玩家行为](player-behavior.md)。
