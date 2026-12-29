# 可选 SDK 宏系统

BlackEngine 主引擎不默认加载任何第三方 SDK。宏注册表 `src/tools/SdkMacros.wang` 与仓库清单 `tools/sdk-repos.json` 随引擎发布；各 SDK / TeamVoice 是 README 关联的**独立兄弟 Git 仓库**（Unity UPM 风格可选包）。`tools/sdk-repos.ps1`（`be sdk list|status|ensure`）仅在显式需要时克隆对应仓库；`tools/sdk-macros.ps1` 按工程选择解析、验证并驱动兄弟仓库源码的暂存/编译/打包，`tools/test-sdk-macros.ps1` 覆盖宏组合、平台兼容、缺库报错与禁用边界。

## 宏清单

宏名一律 `SDK_` 大写下划线，匹配当前 Wang Release 与 `../wang/libraries` 可选官方库的按需引入；**不使用**宏时无需安装官方可选库。

| 宏 | 官方 SDK 名称 / 用途 | 兼容平台 |
| --- | --- | --- |
| `SDK_ALIPAY` | 支付宝小程序/登录支付适配器 | `android`、`app`、`ios` |
| `SDK_GOOGLE_PLAY` | Google Play 游戏服务 | `android` |
| `SDK_IOS` | iOS 平台原生能力（Game Center / IAP 等） | `ios` |
| `SDK_MINIGAME_WX` | 微信小游戏 SDK，官方包名为 `SDK-MiniGame-WX`（连字符） | `wechat` |
| `SDK_PHONE_LOGIN` | 手机号一键登录（可与平台 SDK 组合） | `android`、`app`、`ios` |
| `SDK_TAPTAP` | TapTap 平台与 TapTap 小游戏 | `app`、`taptap` |
| `SDK_TEAMVOICE` | `BlackEngine-TeamVoice` 开黑语音 AOT 核心（`FEATURE_TEAMVOICE`） | 全部 8 个平台（App 与小游戏一致） |
| `SDK_TENCENT` | 腾讯渠道/登录能力 | `android`、`app`、`ios`、`macos`、`windows` |

微信小游戏 SDK 的**包名**是 `SDK-MiniGame-WX`，在宏系统中对应 `SDK_MINIGAME_WX`。不要把连字符包名直接写入宏列表。

## 规范顺序与位掩码

`Macros.wang` 按宏名字典序确定规范顺序，第 `i` 位权值为 `2^i`，全量 `FullMask() = 255`：

| 位值 | 宏 |
| --- | --- |
| 1 | `SDK_ALIPAY` |
| 2 | `SDK_GOOGLE_PLAY` |
| 4 | `SDK_IOS` |
| 8 | `SDK_MINIGAME_WX` |
| 16 | `SDK_PHONE_LOGIN` |
| 32 | `SDK_TAPTAP` |
| 64 | `SDK_TEAMVOICE` |
| 128 | `SDK_TENCENT` |

- `Validate(names)` / `Decode(text)` 拒绝未知宏、重复宏、空项与首尾空白；错误形如 `unknown_macro:SDK_FAKE`、`duplicate_macro:SDK_IOS`、`bad_macro:`。
- `Encode(mask)` 输出字典序逗号分隔的规范字符串；`ValidateForPlatform(names, platform)` 额外校验平台兼容，错误形如 `incompatible_platform:SDK_MINIGAME_WX:ios`、`unknown_platform:harmonyos`。
- 位值不随平台变化：`SDK_TAPTAP` 在 `app` 与 `taptap` 的掩码都是 `32`。平台列表固定为 `android`、`app`、`douyin`、`ios`、`macos`、`taptap`、`wechat`、`windows`；小游戏平台为 `wechat`、`douyin`、`taptap`。
- 不使用位运算符（Wang 无 `^ & | << >>`）；`Has` 用整数取余 `(mask % (bit * 2)) >= bit`，保证解释器与 native AOT 一致。

## 可选依赖与门控规则

- **默认全部关闭**：空宏集掩码为 0，规范化字符串为空串。
- **独立仓库按需**：只有启用宏时，才从 README 登记的兄弟目录（`../BlackEngine-SDK-*`、`../SDK-MiniGame-WX`、`../BlackEngine-TeamVoice`）暂存源码；缺失时 `tools/sdk-macros.ps1` 明确报错 `missing_sibling_repo`，由用户或 Agent 显式执行 `be sdk ensure <MACRO|all>` 从官方 HTTPS 仓库克隆，绝不隐式下载或复制源码进引擎。
- **官方 Wang 库可选**：官方库位置不写死 `../wang/libraries`，由 `Get-BeWangLibraries`（`be libraries`）从当前 `WANG_EXE` / `WANG_HOME` / `WANG_LIBRARIES` 解析；只有启用项且解析成功时按需引入，不复制官方库源码，不按 PATH、debug 或历史目录切换编译器。
- **禁用包不进产物**：未启用宏对应的适配器源码**不暂存、不编译、不打包**，导出中不得出现其代码、配置或资源。启用宏但缺少兄弟仓库或适配器时必须显式报错，不允许静默跳过或降级。
- `tools/sdk-macros.ps1` 按工程配置与命令行计算规范掩码并输出可复现结果；相同宏集合无论输入顺序都得到相同掩码和规范化文本。

## 凭据边界

- 工程源码、场景、`minigame.settings.json` 与任何导出目录**禁止**写入 AppSecret、签名私钥、服务端令牌、支付密钥或测试账号凭据。
- `appid` / `applicationId` 只是公开标识，**不是**凭据，也不能代替授权验证。
- 凭据由宿主或发布流水线在运行时/签名阶段注入；任何代码热更与远程资源通道只下发签名 WBC/元数据/资源，不下发凭据或可执行文件。
- 小游戏线上热更只下发签名 WBC/元数据/资源；iOS/iPadOS/macOS 线上热更必须纯解释执行，禁止 `PROT_EXEC`、`dlopen` 与 JIT。

## 调用入口

```wang
import "../src/tools/SdkMacros.wang" as macros;

// 常用查询
const all = macros.AllMacros();              // 8 项字典序宏名
const mask = macros.BitOf("SDK_TAPTAP");     // 32
const ok = macros.ValidateForPlatform(names, "taptap");
const canonical = ok.Canonical;              // "SDK_TAPTAP"
const enabled = ok.Enabled;                  // List<string>
```

状态全部经参数显式传递；模块无顶层 `var` 全局，不持有跨调用可变单例。

## 验证

已执行并通过（macOS arm64 宿主）：

```powershell
pwsh -NoProfile -Command ". ./scripts/guard.ps1; $w = Get-Wang; Invoke-BeProcess $w @('test','src/tools/SdkMacros.wang','--strict','-j','1') 180; Invoke-BeProcess $w @('test','src/tools/SdkMacros.wang','--strict','-j','1','--native') 240"
pwsh -NoProfile -File ./tools/test-sdk-macros.ps1
openspec validate sdk-macros-taptap --strict --no-interactive
```

`tools/test-sdk-macros.ps1` 必须覆盖：未知/重复宏拒绝、掩码与规范串往返、平台兼容拒绝、禁用适配器不暂存/不编译/不打包、导出无凭据。真实平台 SDK 授权、登录回调、支付与 TapTap 真机行为均为**未验证**，需各平台账号与设备另行验收。
