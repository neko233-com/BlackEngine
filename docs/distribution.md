# Windows 发行与分发接口

BlackEngine 工具、编辑器和 PM 的正式入口见 [Windows 工具发行](windows-release.md)。默认选择免安装 ZIP，安装版用布尔开关 `-Msi` 启用。用以下命令检查发布计划，两条命令均不构建发行物。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 pack plan
pwsh -NoProfile -File ./tools/be.ps1 pack plan msi
```

旧入口 `tools/msi.ps1` 的工具分支已转发到 `scripts/pack.ps1`。原 `-Formats exe,zip` 和 `-Formats zip` 选择含可执行文件的 ZIP。编译 MSI 需单独显式指定 `-Msi`。不再从该入口发布旧 WiX v3 模板或同时生成多种格式。游戏使用单独的 [Windows Player](windows-player.md) 流程，保留 `-Player` 入口和独立应用标识。

## 历史配置接口

[src/tools/distribution.wang](../src/tools/distribution.wang) 和 [tests/distribution.test.wang](../tests/distribution.test.wang) 保留早期的配置与清单文本接口。下文为旧格式参考，当前 Windows 工具发行由 [windows-release.ps1](../scripts/windows-release.ps1) 生成安装定义。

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
