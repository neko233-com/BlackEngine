# BlackEngine

BlackEngine 是以 Wang 编写的 2D/3D 游戏引擎、原生编辑器和工具链。引擎自有模块与库在本仓库中维护；GUI、通用 Wang 包和第三方依赖按各自锁文件解析。

## Release

[BlackEngine 0.4.4 · macOS arm64 Full](https://github.com/neko233-com/BlackEngine/releases/tag/v0.4.4) 包含项目 Studio、Agent 绘制接口和媒体模块。Windows x64 ZIP 和 MSI 需要原生 Windows 构建机，未列为本版下载。

进入项目后选择「资源 → 项目 Studio」，或运行 `pwsh -NoProfile -File ./tools/be.ps1 editor inspect ./MyGame studio` 查看七种配方。[使用图标、GIF、光标与 MP4](docs/agent-cli.md#项目图片光标和视频)。

发布记录见 [CHANGELOG.md](CHANGELOG.md)。下载后先按发行页的 SHA256SUMS 校验。

## 开发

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

## 文档

- [项目与模板](docs/projects.md)
- [编辑器工作区](docs/unified-editor.md)
- [场景与组件](docs/components.md)
- [UI](docs/ui.md)
- [Player 构建](docs/players.md)
- [各平台图形后端](docs/graphics-backends.md)
- [Web 与小游戏](docs/mini-games.md)
- [业务模块边界](docs/business-modules.md)
