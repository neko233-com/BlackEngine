# Steam SDK（可选开发库）——离线 API 模型，非真接入

## 0. 一句话边界

`src/lib/steam_sdk.wang` 是**纯 Wang 的 Steam 风格 API 模型 / 占位库**：成就、统计、Rich Presence、
排行榜、Overlay 状态、AppId / 用户句柄、能力探测、序列化全部是确定性离线状态机。
它**没有**加载 DLL、**没有** FFI、**没有**联网、**没有**云存档、**没有**墙钟/随机、
**没有**全局可变状态。**不是 Steamworks 接入，也不冒充 Steamworks 接入。**

真接入状态：`[blocked]` —— 本机无 Steam 安装、无 `steamworks_sdk` 目录、无 `steam_api64.dll`、
无 SDK 授权验证；仓库禁止 C/C++/C#/Rust，不允许把 SDK 源码或 DLL  vendored 进仓库。

## 1. 只读搜索结论（本机实测）

命令（只读）：`rg -n -i "steam" <repo> -g '!build' -g '!dist' -g '!.git' -g '!*.png' -g '!*.zip'`

- BlackEngine 仓库全量：**无任何** Steam / Steamworks / steam_api64 相关代码或资源。
- `Test-Path "C:\Program Files (x86)\Steam"` → `False`。
- `Test-Path "<repo>\steamworks_sdk"` → `False`。
- FFI 规则依据（只读 `wang/docs/ffi.md`、`wang/docs/language-reference.md`、`wang/docs/parity.md`）：

| 规则 | 依据 | 对本库的含义 |
|---|---|---|
| 库绑定块 `extern "kernel32.dll" { fn ...; }`，库名是源码字面量 | `ffi.md` §1 | 真绑定文件里 DLL 名必须写字面量 `"steam_api64.dll"` |
| `ptr.to_cstr` 在 native AOT **只接受字面量** | `ffi.md` §4.1 | 函数名也只能写字面量，不拼字符串 |
| native AOT 走 `wang_ffi_resolve`（Windows `LoadLibraryA`/`GetProcAddress`） | `ffi.md` §3 / §8 | 未绑定 extern 在 native 构建期显式报错，不静默返回 0 |
| `lib.open/sym/close` 仅解释器分派，native AOT 尚未接线 | `ffi.md` §8 | 真能力探测在 native 下不能直接依赖 `lib.open` |
| 标量参数总数 ≤ 14、浮点 ≤ 8；混参允许 | `ffi.md` §4 / §6 | Steamworks 平面导出参数少，上限不构成障碍 |
| 结构体/枚举按值传参返回不支持；出参用 `ptr`；回调不支持 | `ffi.md` §6 | `bool *pbAchieved` / `int32 *pnStat` 一律用 `ptr.alloc` 出参 |
| 缺库/缺符号显式报错（退出码 1），禁止静默降级 | `ffi.md` §5 | 离线模型所有远端调用返回 `blocked_error`，不返回假成功 |
| Windows x64 解释器 + native 双侧实跑；Linux/macOS/ARM64 未实跑 | `ffi.md` 顶部/§8 | 真接入只在 Windows x64 有可复现路径；其他平台未验证 |

本库**没有** `extern` 块、没有 `ptr.*` / `lib.*` 调用，因此上面所有 FFI 细节只是"未来怎么接"的依据，
不是本库已经具备的能力。

## 2. 公开 API（PascalCase）

导入：`import "../src/lib/steam_sdk.wang" as steam;`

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
  `to_string(float64)` 差异。id / name / key / value 不得含 `|` 或换行（离线模型约束）。
- `SteamScenario()` 两次调用返回逐字节相同文本；`SteamSerialize(SteamDeserialize(text)) == text`。

能力探测返回值（固定，反映本机事实）：

```text
dll_found=false sdk_path="" ffi_ready=false status="blocked"
dll_found=0 sdk_path="" ffi_ready=0 status=blocked   // SteamCapabilityText 文本形态
```

## 3. 真 SDK 接入步骤（当前 `[blocked]` / 路径 `未验证`）

> 以下步骤没有在本机执行；写"未验证"的部分不代表已跑通，也不代表仓库已获得 Valve 授权。

1. **获取并授权 Steamworks SDK** `[blocked]`：从 Valve 合作伙伴站点下载安装，确认 AppID 与
   发布权限。本机无 SDK、无授权验证，此步不成立。
2. **放置运行时 DLL** `[未验证]`：把 `steam_api64.dll`（x64）放到产物同目录或系统 PATH 可见位置。
   本机无该 DLL；缺库时 Wang FFI 必须显式报
   `ffi: cannot open library "steam_api64.dll": ...`，不得静默降级。
3. **新建绑定层** `[planned]`：`src/lib/steam_sdk_bindings.wang`，用字面量 DLL 名声明：

   ```wang
   extern "steam_api64.dll" {
       fn SteamAPI_Init() -> int;
       fn SteamAPI_Shutdown() -> void;
       fn SteamAPI_RunCallbacks() -> void;
       fn SteamAPI_IsSteamRunning() -> bool;
       fn SteamUserStats() -> ptr;
       fn SteamFriends() -> ptr;
       fn SteamUser() -> ptr;
       fn SteamUtils() -> ptr;
       fn SteamAPI_ISteamUserStats_SetAchievement(p: ptr, name: ptr) -> bool;
       fn SteamAPI_ISteamUserStats_GetAchievement(p: ptr, name: ptr, achieved: ptr) -> bool;
       fn SteamAPI_ISteamUserStats_SetStatInt32(p: ptr, name: ptr, value: int) -> bool;
       fn SteamAPI_ISteamUserStats_GetStatInt32(p: ptr, name: ptr, value: ptr) -> bool;
       fn SteamAPI_ISteamUserStats_SetStatFloat(p: ptr, name: ptr, value: float64) -> bool;
       fn SteamAPI_ISteamUserStats_GetStatFloat(p: ptr, name: ptr, value: ptr) -> bool;
       fn SteamAPI_ISteamUserStats_RequestCurrentStats(p: ptr) -> bool;
       fn SteamAPI_ISteamUserStats_StoreStats(p: ptr) -> bool;
       fn SteamAPI_ISteamUserStats_FindLeaderboard(p: ptr, name: ptr) -> uint64;
       fn SteamAPI_ISteamUserStats_UploadLeaderboardScore(p: ptr, handle: uint64, method: int, score: int, details: ptr, details_count: int) -> bool;
       fn SteamAPI_ISteamUserStats_DownloadLeaderboardEntries(p: ptr, handle: uint64, data_request: int, start: int, end: int) -> bool;
       fn SteamAPI_ISteamFriends_SetRichPresence(p: ptr, key: ptr, value: ptr) -> bool;
       fn SteamAPI_ISteamFriends_ClearRichPresence(p: ptr, key: ptr) -> void;
       fn SteamAPI_ISteamFriends_GetRichPresence(p: ptr, key: ptr) -> ptr;
       fn SteamAPI_ISteamFriends_ActivateGameOverlay(p: ptr, dialog: ptr) -> void;
       fn SteamAPI_ISteamFriends_ActivateGameOverlayToWebPage(p: ptr, url: ptr) -> void;
   }
   ```

   入口名/签名**必须对照已安装 SDK 的 `steam_api.h` / `isteamuserstats.h` / `isteamfriends.h`
   复核**；本文件只是候选清单，未验证。`ptr` 出参用 `ptr.alloc` 分配并配对 `ptr.free`；
   string 入参用字面量 `ptr.to_cstr`（native AOT 限制）。所有名字保持源码字面量。
4. **能力探测接真** `[planned]`：把 `SteamCapabilityProbe()` 换成真实探测
   （`ptr.resolve("steam_api64.dll", "SteamAPI_Init")` 或宿主侧 DLL 存在性检查），
   成功才把 `ffi_ready` 置 true；失败保持 `status="blocked"`，不得假 true。
   native 路径注意 `lib.open` 尚未接线（`ffi.md` §8）。
5. **替换 facade 的远端调用** `[planned]`：`SteamRequestUserStats` / `SteamStoreUserStats` /
   `SteamFindLeaderboard` / `SteamUploadLeaderboardScore` / `SteamRequestLeaderboardEntries` /
   `OverlayOpenUrl` 从 `blocked_error` 改为走绑定层；离线模型保留为无 DLL 时的可测 fallback。
6. **native AOT 验证** `[未验证]`（本机未执行，先列出命令）：

   ```powershell
   $w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
   & $w check src\lib\steam_sdk_bindings.wang
   & $w build-bin src\lib\steam_sdk_bindings.wang --backend native --no-plugins -o build\steam-probe
   & $w test tests\steam_sdk.test.wang -j 1 --native
   ```

   未绑定 extern 必须在 native 构建期显式报错（含函数名），不能生成零返回桩。
   非 Windows 平台 FFI 仍未实跑，写 `[blocked]`。

## 4. 验证矩阵（本轮实跑）

| 项 | 命令 | 结果 |
|---|---|---|
| 库语法 | `& $w check src\lib\steam_sdk.wang` | exit 0：`ok: 1 module(s), 59 function(s), 6 struct(s)` |
| 测试语法 | `& $w check tests\steam_sdk.test.wang` | exit 0：`ok: 2 module(s), 65 function(s), 6 struct(s)` |
| 解释器套件 | `& $w test tests\steam_sdk.test.wang -j 1 -v` | exit 0：`6 passed, 0 skipped, 0 failed, 6 total` |
| native AOT 套件 | `& $w test tests\steam_sdk.test.wang -j 1 --native -v` | exit 0：`native: 6 passed, 0 failed, 0 unsupported, 1 file(s)` |
| 全量测试 | 未跑（按要求"不要跑全量"） | 未验证 |

证据输出（解释器与 native 双侧逐字一致）：

```text
steam-sdk capability evidence: dll_found=0 sdk_path="" ffi_ready=0 status=blocked blocked_calls=7
steam-sdk determinism evidence: bytes=221 runs=3 identical=1
steam-sdk duplicate evidence: count=1 dup_code=duplicate repeat_code=already_unlocked
steam-sdk leaderboard evidence: order=alice,bob,carol,dave ranks=1224
steam-sdk crud evidence: ach=2 unlocked=1 kills=12
steam-sdk roundtrip evidence: bytes=221 ach=2 lb=3
```

注：`ranks=1224` 是四位单数字 rank 拼接：`alice=1, bob=2, carol=2, dave=4`。

## 5. 仓库纪律

- 引擎代码 100% Wang；本库不含 C/C++/C#/Rust，也不把第三方 DLL 放入仓库。
- 未改 `docs/interface-lock.md`：本库是新增叶子库，未触碰任何冻结签名。
- 并行纪律：仅新增 `src/lib/steam_sdk.wang`、`tests/steam_sdk.test.wang`、`docs/steam-sdk.md`；
  未做 git 写操作，未跑全量。