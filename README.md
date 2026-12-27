# BlackEngine

BlackEngine 是以 Wang 编写的 2D/3D 游戏引擎、原生编辑器和工具链。引擎自有模块与库在本仓库中维护；GUI、通用 Wang 包和第三方依赖按各自锁文件解析。

## Release

[BlackEngine 0.4.4 · macOS arm64 Full](https://github.com/neko233-com/BlackEngine/releases/tag/v0.4.4) 包含项目 Studio、Agent 绘制接口和媒体模块。Windows x64 ZIP 和 MSI 需要原生 Windows 构建机，未列为本版下载。

进入项目后选择「资源 → 项目 Studio」，或运行 `pwsh -NoProfile -File ./tools/be.ps1 editor inspect ./MyGame studio` 查看七种配方。[使用图标、GIF、光标与 MP4](docs/agent-cli.md#项目图片光标和视频)。

发布记录见 [CHANGELOG.md](CHANGELOG.md)。下载后先按发行页的 SHA256SUMS 校验。

## 开发

首次贡献请读 [PR 规范与验证指南](CONTRIBUTING.md)。在 BE 主窗口使用 [BuildConfig 构建流水线和 CDN 管理](editor/README.md#buildconfig-构建流水线)。

用 [PM 工作台](editor/README.md#pm-工作台与设计参考图)安排功能和美术交付。项目 `PM/` 与 `assets/` 同级，`assets/` 下以 `_` 开头的文件或目录可预览且不入包。

需要 pwsh 7.7+ 和仓库解析的 Wang Release 编译器。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 dev
pwsh -NoProfile -File ./tools/be.ps1 build
pwsh -NoProfile -File ./tools/be.ps1 test auto
pwsh -NoProfile -File ./tools/be.ps1 editor
```

用 [增量开发循环](docs/fast-dev.md) 选受影响测试。Windows ZIP 与 MSI 见 [发行流程](docs/windows-release.md)，macOS arm64 ZIP 由 `scripts/pack-universal.ps1 -Target macos-arm64` 原生生成。

## 引擎

- Entity、Component、Scene、Prefab、Canvas、输入、渲染和物理都位于 BlackEngine 仓库的源码模块中。
- 物理使用确定性固定 tick；渲染与模拟解耦。
- 内置游戏库位于 `packages/`；业务产品和第三方模块按需作为外部依赖。
- Editor 使用独立锁定的 `wang-gui`；不会将 GUI 源码复制进 BlackEngine。

## FlyPet3D 离线首包与热更实测

Apple M4 本地实测，Mac 记录一次完整流程，微信取最终版本连续三轮各列中位数。编译器与微信 Wasm 运行时均已准备好。首包重新生成应用或完整小游戏工程，热更改动 Wang 默认伙伴和登录徽标。不含工具链安装、上传、下载或平台审核。

| 工程与操作 | 首包 | 热更或增量 | 计时终点 |
|---|---:|---:|---|
| 团结 tuanjie-project-sf，项目方提供的约数 | 10 分钟 | 2 分钟 | 原构建流程，未在此机复测 |
| FlyPet3D · macOS Metal | 41.80 秒 | 14.01 秒 | 首包含无窗口数据对照，增量到生成签名更新，14.18 秒时同进程生效 |
| FlyPet3D · 微信小游戏 local | 8.88 秒 | 8.63 秒 | 完整导出与宿主测试，增量另做差异重组与摘要比对 |

### 为什么这次 BE 用时较短

Mac 首包中，原生构建占 24.07 秒，包含 AOT 和检查 7.22 秒、资源烘焙 6.99 秒、组装和签名 9.86 秒。FlyPet3D 的四条航线已有预处理的地图几何和体积云。构建并行处理图标、仪表、体积数据和着色器，主程序与天空编辑器共享结果。其余时间包含与 Godot 基准数据的对照。

Mac 热更重新编译 Wang 业务，复用输入和摘要均匹配的 Metal 结果，跳过宿主和编辑器的重新链接。14 个 `StreamingAssets` 资源包只有登录包变更，加上业务模块和清单共 559,218 字节。微信复用核验过的 Brotli 切片，差异只有业务包、登录图和索引，连同清单共 1,201,167 字节。微信数据是本地打包与重组验证，业务代码仍随小游戏版本交付。

微信三轮首包为 8.59–9.24 秒，增量为 7.17–9.42 秒。到完整工程组装结束的中位数分别为 6.50 和 5.29 秒。增量还需验证基线、生成差异、重组和比对目标，因此改动字节少时，整条流水线也可能比首包更久。

在 FlyPet3D 项目根目录分别运行 `pwsh -NoProfile -File tools/check-main.ps1 -Mac`、`python3 tests/streaming.py` 和 `python3 tests/wechat-update.py` 可复测。两个项目的内容规模、平台、缓存状态和验证流程不同。要定位团结的耗时，需对齐这些条件并对照导入、编译、压缩、签名等分段日志，不能用上表推算引擎性能倍数。

## 文档

- [项目与模板](docs/projects.md)
- [编辑器工作区](docs/unified-editor.md)
- [场景与组件](docs/components.md)
- [UI](docs/ui.md)
- [Player 构建](docs/players.md)
- [各平台图形后端](docs/graphics-backends.md)
- [Web 与小游戏](docs/mini-games.md)
- [业务模块边界](docs/business-modules.md)
