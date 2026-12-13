# BlackEngine — distribution / 分发打包

纯 Wang 配置与文本生成 + PowerShell 包装器。目标：打包时可选分辨率/帧率，产出 exe/zip，
并额外支持 MSI 路径（二选一或全打）。MSI 仅在作者工具链存在时编译，缺失即硬阻塞。

## Windows 图形 Player（独立于旧的 WiX v3 模板）

从仓库根目录执行：

```powershell
pwsh -NoProfile -File ./tools/msi.ps1 -Player -VerifyInstall
```

此命令使用 WiX v5 编译 x64 图形应用的 per-user MSI，在本机安装并启动安装目录里的原生产物，
检查 GPU 回读、签名颜色和几何更新、离线恢复及回滚。命令、证据和边界见 [Windows Player](windows-player.md)。
此路径不使用下文的 WiX v3 占位模板，也不会打包 CLI、编辑器或 Web 运行时。

## 历史分发模板能力（2026-12-11）

| 能力 | 状态 | 证据 |
|---|---|---|
| 配置解析/校验、清单文本、WiX v3 `.wxs` 模板、`estimate_payload` | `[implemented]` | `wang check src/tools/distribution.wang` → ok；`wang test tests/distribution.test.wang -j 1` → 9/9；`--native` → 9/9 |
| `-Formats exe,zip` 复用 `scripts/pack.ps1` | `[implemented]` | `pwsh ... -File .\tools\msi.ps1 -Formats exe,zip`：zip 0.33 MB、3 个 exe、SHA256SUMS 落盘，exit 0 |
| `-Formats exe,zip,msi` 工具链缺失时阻塞 | `[blocked]` candle.exe / light.exe / wix.exe / dotnet.exe 均 MISSING（本机只有 `C:\WINDOWS\system32\msiexec.exe`） | 命令输出 `[blocked] MSI authoring toolchain missing: candle.exe, light.exe, wix.exe, dotnet.exe`，exit 2 |
| 实际编译 `.msi` | `[unverified]` 工具链缺失，成功路径从未执行 | 模板生成已验证；GUID 仍为占位符 |

`msiexec.exe` 是安装运行时，不是打包编译器，不能替代 WiX 作者工具。旧的 v3 占位模板未用于生成实际 Player MSI。

## 文件

- `src/tools/distribution.wang` — 纯 Wang：配置、校验、清单、`.wxs` 模板、payload 估算，零全局可变状态。
- `tests/distribution.test.wang` — 9 个测试（解释器 + native 双绿）。
- `tools/msi.ps1` — PowerShell 包装器：探测工具链、调 Wang 生成文本、复用 `pack.ps1`、可选 MSI 编译。
- 本文档。



## Wang API

```
class DistributionConfig {
    version: string; width: int64; height: int64; target_fps: int64;
    profile: string;          // debug | release
    platforms: List<string>;  // 顺序即输出顺序；第一个平台决定产物名标签
    exe: bool; zip: bool; msi: bool;
    features: List<string>;   // feature flags
}
class ValidationResult { ok: bool; errors: List<string>; warnings: List<string>; msi_blocked: bool; }
class Payload { artifacts: List<string>; count: int64; sums_file: string; wxs_file: string; }

config_new(version, width, height, fps, profile) -> DistributionConfig
set_formats(cfg, "exe,zip,msi")                 // 幂等：先清三位再置位
add_platform(cfg, name) / add_feature(cfg, flag) // trim + 去重，保序
parse_config(text) -> DistributionConfig        // key: value / # 注释 / 未知键忽略
validate(cfg, wix_available) -> ValidationResult
estimate_payload(cfg) -> Payload
manifest_text(cfg, wix_available) -> string
wxs_text(cfg) -> string
artifact_exe/artifact_zip/artifact_msi(cfg) / sha256_file() / wxs_file(cfg) / format_csv(cfg)
int_text(i64) / parse_i64(s, fallback) -> 确定性字符串工具
```

### 配置校验规则

- `version` 非空；`width > 0`、`height > 0`、`target_fps > 0`（整数）。
- `profile` 只能是 `debug` 或 `release`。
- `exe/zip/msi` 至少选一种；`platforms` 至少一项。
- 非 `windows` 平台只给 `[planned]` 警告（只有 windows 接到 `pack.ps1`）。
- `msi` 选中且 `wix_available=false`：配置仍 `ok=true`，但 `msi_blocked=true`，warning 写明
  `[blocked] MSI authoring toolchain missing: candle.exe, light.exe, wix.exe, dotnet.exe`。
  包装器据此 exit 2，绝不静默降级。

### 解析键

`version` / `width` / `height` / `fps`（别名 `target_fps`）/ `profile` / `platforms`（csv） /
`formats`（csv）/ `exe` `zip` `msi`（true|yes|1）/ `features`（别名 `feature_flags`，csv）。

### 产物名模板

`blackengine.exe` · `blackengine-<version>-<platform>-x64.zip` ·
`blackengine-<version>-<platform>-x64.msi` · `SHA256SUMS.txt` · `blackengine-<version>.wxs`。
`estimate_payload` 只计选中的格式，顺序固定 `exe → zip → msi`。

## 清单文本（manifest.txt）

固定键序的 `key: value`，`#` 开头为注释。含 `version`、`resolution`、`width`、`height`、
`target_fps`、`profile`、`platforms`、`formats`、`format.exe/zip/msi`、`feature_flags`、
三个 `artifact.*` 模板、`payload_count`、`sha256sums`、`wxs_source`、`wix_available`、
`msi_blocked`、`wix_status`、`wxs_note`、`config_ok`。同一配置二次生成同字节（测试断言）。

## WiX v3 `.wxs` 模板

`wxs_text()` 生成完整 XML：主 exe 的 `<File Source="blackengine.exe">`、4 段式 `Product/@Version`
（如 `0.2.0` → `0.2.0.0`）、`BE_WIDTH/BE_HEIGHT/BE_RESOLUTION/BE_TARGET_FPS/BE_PROFILE/
BE_PLATFORMS/BE_FEATURES` 属性，以及 HKCU 注册表键 `Software\BlackEngine` 的占位写入。

模板头部明确写：`WXS SOURCE TEMPLATE ONLY: not compiled into .msi on this machine`。
`UpgradeCode` 和组件 `Guid` 是 `PUT-STABLE-GUID-HERE` 占位符，真正编译前必须替换成稳定 GUID。

## 包装器用法

```powershell
$w = ".\tools\msi.ps1"

pwsh -NoProfile -File $w -Formats exe,zip
pwsh -NoProfile -File $w -Formats exe,zip,msi   # 本机 exit 2 + [blocked]
pwsh -NoProfile -File $w -Formats msi -OutDir .\dist\manual
pwsh -NoProfile -File $w -Formats exe,zip -Width 320 -Height 180 -Fps 30 -Features shadows,editor
```

参数：`-Formats`（默认 `exe,zip`）、`-Version`（空则读 `wang.toml`）、`-Width`（640）、
`-Height`（360）、`-Fps`（60）、`-Profile`（release）、`-Platforms`（windows）、`-Features`、
`-OutDir`（把清单/wxs/产物复制出去）、`-SkipPack`（只校验并报告，不跑 pack）。

流程：
1. 解析 formats（去重、非法值直接报错）。
2. 探测 `candle/light/wix/dotnet`；只在 PATH 与常见安装目录（含 `WiX Toolset v3*`）里找，
   `msiexec.exe` 单独标注为运行时。
3. `Push-Location` 到临时目录后 `wang run src/tools/distribution.wang -- ... --out generated`
   —— Wang 沙箱根是进程 cwd，`--out` 必须相对 cwd；生成 `manifest.txt` + `.wxs`。
4. 读清单并打印中文/英文报告。msi 选中且工具缺失 → `exit 2`。
5. exe/zip 走 `scripts\pack.ps1 -Version <ver>`（只读调用，不修改它）；zip + SHA256SUMS 落在 `dist\`。
6. 仅当工具存在时尝试 `candle` → `light` 编译 `.wxs`，并打印 `[unverified]`。
7. `-OutDir` 给定时复制产物到目标目录。

## 验证记录（2026-12-11，本机）

```powershell
$be = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $be check src\tools\distribution.wang
# ok: 3 module(s), 88 function(s), 5 struct(s)

& $be test tests\distribution.test.wang -j 1
# 9 passed, 0 skipped, 0 failed, 9 total

& $be test tests\distribution.test.wang -j 1 --native
# native: 9 passed, 0 failed, 0 unsupported, 1 file(s)

pwsh -NoProfile -File .\tools\msi.ps1 -Formats exe,zip,msi
# [blocked] MSI authoring toolchain missing: candle.exe, light.exe, wix.exe, dotnet.exe ; EXIT=2

pwsh -NoProfile -File .\tools\msi.ps1 -Formats exe,zip -OutDir $env:TEMP\dist-outdir
# pack: blackengine-0.3.0-windows-x64 ; 3 exe ; zip 0.33 MB ; smoke frame:640x360 ; EXIT=0
```

exe/zip 验证时先备份 `dist\`，跑完恢复，仓库未留下大产物；`dist\` 本身在 `.gitignore` 中。

## 已知限制

- 旧的 v3 MSI 路径 `[unverified]`：`wxs_text()` 生成的 `.wxs` 只是源码模板。
- 非 windows 平台只有清单占位，没有 `pack.ps1` 产物（按 `[planned]` 处理）。
- 分辨率/帧率写入 `.wxs` 的属性与注册表占位；运行期是否读取这些键取决于引擎侧，当前引擎未消费，
  属配置/分发层能力，不宣称已改变渲染行为。