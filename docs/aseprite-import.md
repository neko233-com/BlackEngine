# ASEprite 资产导入

`packages/wang-aseprite` 是官方 `neko233-com/wang-aseprite` v0.3.0 的 vendored 副本（纯 Wang，依赖内建 `binary`/`zlib` 包，并随包附带 `src/Zlib.wang` 本地实现以兼容未内置 zlib 的编译器），支持 `.aseprite` 的帧/图层/cel/tag/调色板/slice 解析、tilemap cel flip flags，以及 separable blend mode 合成。

离线核心工具：`src/tools/AsepriteImport.wang`

```bash
wang build-bin src/tools/AsepriteImport.wang -o build/aseprite-import
./build/aseprite-import/blackengine input.aseprite output.png 0
```

- 参数：`<input.aseprite> <output.png> [frame]`，frame 缺省 0。
- 输出：按帧合成的 RGBA8 PNG（`core/Png.wang` 编码），标准输出打印 `OK WxH frames=N layers=M`。
- 解析失败/不支持帧返回非零退出码。

## 项目管线入口（推荐）

```powershell
pwsh -NoProfile -File ./tools/be.ps1 asset aseprite PROJECT assets/art/hero.aseprite [FRAME]
```

- 输入必须是工程 `assets/` 下的 `.aseprite` 普通文件，拒绝链接、`..`、`~` 结尾资源。输出默认写到同目录同名的 `.png`，覆盖旧输出时用同目录临时文件原子替换。
- 首次使用或 Wang 源码更新时自动把 `AsepriteImport.wang` 以 native AOT 构建到 `build/aseprite-import/blackengine`，随后复用缓存。
- 导入成功后自动执行 `asset-guid.ps1 -Action ensure`，为 `.aseprite` 和生成的 `.png` 补齐 `.meta` 侧车；生成的 PNG GUID 在重复导入时保持不变。
- 标准输出单行 JSON：`format=blackengine.aseprite/1`、`asset`、`output`、`frame`、`width`、`height`、`frames`、`layers`、`bytes`、`sha256`、`guid`。
- 当前只导出单帧 PNG；多帧导入和编辑器自动热转换暂未接入，按需手动指定 `FRAME`。

## 测试

```powershell
pwsh -NoProfile -File ./tools/test-aseprite-import.ps1
```

2026-12-20 macOS：真实 native AOT 导入 2×2 indexed fixture，输出 86 B PNG；重复导入摘要/GUID 不变，`be asset verify` 通过，非法帧/扩展名/路径穿越/`~` 路径 4 项拒绝。Wang 单测 `tests/AsepritePackage.test.wang` 覆盖 vendored 包解析与合成（VM + native 1/1）。

## macOS/Linux 交叉编译 Windows（Kiri + MinGW + Wine）

```powershell
# 通用：把任意 Wang 入口交叉编译为 Windows x86_64 PE，可选在 Wine 跑
pwsh -NoProfile -File ./tools/cross-windows.ps1 -Entry scripts/kiri/windows-smoke.wang -Run

# ASEprite 全链路：交叉编译 AsepriteImport.wang 并在 Wine 校验 PNG/拒绝路径
pwsh -NoProfile -File ./tools/test-aseprite-windows.ps1
```

- `tools/cross-windows.ps1` 默认自动发现 `kiri` 与 Linux Wang CLI（`WANG_LINUX_EXE` / `build/wang-linux-x64` / `~/Projects/wang-bin/wang-linux-x64`，也可 `-Kiri` / `-WangLinux` 指定）；在 `blackengine-kiri-windows:local` 容器（`TARGET_CC=x86_64-w64-mingw32-gcc`）中执行 `wang build-bin ... --target x86_64-pc-windows-msvc --no-plugins`，产物写入 `build/cross-windows/<entry>/blackengine.exe`。
- `-Run` 会在 `WINEPREFIX=/tmp/wine WINEARCH=win64` 下用 Wine 执行 PE；`-NoBuild` 复用已编译 exe；`-FastCompile` 透传快速编译；`-AllowRunFailure` 用于失败路径测试。
- `tools/test-aseprite-windows.ps1` 实测：Windows PE（813,194 B / 0.78 MB）在 Wine 输出 `OK 2x2 frames=1 layers=1`，生成的 86 B PNG SHA-256 `4ff93496…` 与 macOS native 完全一致；重复导入不变，非法帧 9 返回非零且不改写 PNG。