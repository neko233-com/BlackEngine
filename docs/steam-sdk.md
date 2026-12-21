# Steam 客户端与离线测试

## 可选桌面客户端

独立库 [BlackEngine-SDK-Steam](https://github.com/neko233-com/BlackEngine-SDK-Steam/tree/1e77f18) 用 Wang 绑定 Steamworks Flat API。游戏工程按需声明依赖，主引擎无需加载 Steam。参见[接入与验证命令](https://github.com/neko233-com/BlackEngine-SDK-Steam/blob/1e77f18/README.md)和[独立消费示例](https://github.com/neko233-com/BlackEngine-SDK-Steam/tree/1e77f18/examples/Probe)。

在主线程创建一个 `steam.NewClient()`，调用 `Initialize(expectedAppId)` 并检查结果。成功后在宿主循环调用 `RunCallbacks()`，需要时用 `OverlayStatus()` 查询状态，退出时调用 `Shutdown()`。游戏提供获授权的动态库与 App ID。缺库会导致进程明确报错，禁用集成的构建应跳过初始化。

macOS 上 VM、native、AOT 各运行六个契约场景，包含五个测试驱动场景和一个桌面入口拒绝非法 App ID 的场景。真实 FFI 在缺少 `libsteam_api.dylib` 时返回退出码 1。Steam 实连、事件订阅、成就写入、排行榜、云存档、Windows 和 Linux 均未验证。

## 引擎内的离线模型

`src/lib/SteamSdk.wang` 是独立的确定性状态机，不调用 SDK。它用于测试本地玩法，不会向 Steam 写入状态。

导入：`import "../src/lib/SteamSdk.wang" as steam;`

| 分组 | 函数 / 类型 |
|---|---|
| 能力 | `SteamCapability { dll_found, sdk_path, ffi_ready, status }`、`SteamCapabilityProbe()`、`SteamCapabilityText(c)` |
| 会话 | `SteamInit(app_id, user_handle)`、`SteamShutdown(state)`、`SteamIsInitialized`、`SteamGetAppId`、`SteamGetUserHandle`、`SteamSetAppId`、`SteamSetUserHandle`、`SteamFmtI64` |
| 成就 | `Achievement { id, name, unlocked }`、`AchievementDefine`、`AchievementUnlock`、`AchievementIsUnlocked`、`AchievementCount`、`AchievementUnlockedCount`、`AchievementAt` |
| 统计 | `StatsSetInt`、`StatsGetInt`、`StatsHasInt`、`StatsAddInt`、`StatsSetFloat`、`StatsGetFloat`、`StatsHasFloat`、`StatsCountInt`、`StatsCountFloat` |
| Rich Presence | `RichPresenceSet`、`RichPresenceGet`、`RichPresenceHas`、`RichPresenceClear`、`RichPresenceCount` |
| 排行榜 | `LeaderEntry { name, score, rank }`、`LeaderboardSubmit`、`LeaderboardCount`、`LeaderboardRefreshRanks`、`LeaderboardAt`、`LeaderboardRankOf` |
| Overlay | `OverlaySet`、`OverlayIsVisible`、`OverlayOpenUrl` |
| 远端（全部 blocked） | `SteamRequestUserStats`、`SteamStoreUserStats`、`SteamRequestLeaderboardEntries`、`SteamFindLeaderboard`、`SteamUploadLeaderboardScore`、`SteamCloudCall` |
| 序列化 | `SteamSerialize`、`SteamDeserialize`、`SteamScenario`（纯确定性样例） |

约定：

- 所有改状态函数都把 `SteamState` 作为**第一个参数显式传入**；没有全局单例，没有模块级可变对象。
- 所有可变操作返回 `SteamResult { ok, code, message }`，code 取值：`ok` / `duplicate` /
  `already_unlocked` / `not_found` / `invalid` / `blocked_error`。查询函数返回具体值或 `bool`。
- 重复定义同一成就 id → `ok=false, code="duplicate"`，不覆盖原数据；重复解锁 →
  `ok=true, code="already_unlocked"`。
- 排行榜按分数降序**稳定排序**（同分保持提交顺序），并列使用竞赛排名：`100,100,50 → 1,1,3`
  （样例实测 `alice(250)=1, bob(100)=2, carol(100)=2, dave(50)=4`，顺序 `alice,bob,carol,dave`）。
- 序列化为 `|` 分隔的稳定文本；Map 键排序后输出，浮点按 6 位小数定点输出，避免后端
  `ToString(float64)` 差异。id / name / key / value 不得含 `|` 或换行（离线模型约束）。
- `SteamScenario()` 两次调用返回逐字节相同文本；`SteamSerialize(SteamDeserialize(text)) == text`。

能力探测仅返回固定的离线状态。

```text
dll_found=false sdk_path="" ffi_ready=false status="blocked"
dll_found=0 sdk_path="" ffi_ready=0 status=blocked   // SteamCapabilityText 文本形态
```

## 离线回归

```powershell
pwsh -NoProfile -File ./tools/be.ps1 test SteamSdk
```

该命令验证离线模型的确定性、序列化、重复成就和排行榜等行为。真实客户端另按独立库 README 验证。
