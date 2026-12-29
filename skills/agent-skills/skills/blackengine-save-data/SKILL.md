---
name: blackengine-save-data
description: BlackEngine 存档与数据：SaveSystem（JSON 槽位、校验和、版本迁移、自动存档轮换、容量）、src/business 二方服务（Modules/Events/Save/Locale/Dialogue/Logic，默认关闭按需开启）、业务数据与配置热更、业务事件总线、资源图与签名更新（BE4）、实时游戏设置（speed/palette）。用于存档、配置表、事件、数据版本迁移与热更数据。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine 存档与数据

**Related skills:** `game-creator`（本地存储/事件/配置）、`blackengine-gameplay-frame`、`blackengine-gameplay-libraries`。

数据分四层，不要混用：**游戏配置与内容**（可热更的数据）、**局内状态**（Session 内存）、**本地存档**（玩家进度）、**更新包/资源块**（签名分发）。

## 1. 存档

| 方案 | 入口 | 能力 |
| --- | --- | --- |
| 官方独立库 | `packages/blackengine-savesystem` / `BlackEngine-SaveSystem` | JSON 槽位、校验和、版本迁移链、自动存档轮换、槽位上限、JSON 配置、事件 |
| 引擎内置精简版 | `src/business/Save.wang`（经 `src/business/Modules.wang` 的 `save` 选项开启） | 多槽位、确定性文本、Adler-32、逐级迁移；不做 IO（读写在宿主） |

规则：

- 区分**偏好设置 / 永久进度 / 局内检查点 / 缓存**；不要把所有东西塞进一个槽。
- 存档带版本号与迁移链；读档先校验（校验和/结构/范围），**失败保留现场与原文件，不能用默认值覆盖**。
- 留一个旧版本样本做迁移回归；损坏、截断、超限、无效 UTF-8 都要有拒绝用例。
- 自动存档写临时文件再原子替换；槽位上限明确，满了按策略轮换或报错。

## 2. 业务模块（`src/business/`，默认全关）

```wang
import "../business/Modules.wang" as services;
@Version("1")

fn main() {
    const o = services.Options();
    Assert(services.SetEnabled(o, "events", true));
    Assert(services.SetEnabled(o, "save", true));
    Assert(services.SetEnabled(o, "locale", true));
    const s = services.Open(o);
    if (!s.running) { Panic(s.failed_module + " " + s.error); }
    // services.Bus(s) / services.Saves(s) / services.Locale(s) ...
    services.Close(s);
}
```

- 选项：`events`、`auto_reference`、`config_reload`、`audio`、`spine_gpu`、`locale`、`save`、`dialogue`、`logic`。默认五个常规模块关闭，按需开启并设容量。
- 未知选项名 `SetEnabled` 返回 `false`；访问未运行的服务显式报错；`Close` 按逆序释放。
- `dialogue` 注入合法剧本前状态为 `unavailable`，`SetScript` 失败不替换旧剧本。
- 同一会话的模块状态隔离；模块测试：`tests/BusinessModules.test.wang`、`tests/BusinessSave.test.wang`。

## 3. 配置、事件与热更数据

| 主题 | 文档 | 要点 |
| --- | --- | --- |
| 业务表格/数据与热重载 | `docs/business-data.md` | 数据表是外部可替换数据；变更走版本与校验，不在代码里写死 |
| 事件总线 | `docs/business-events.md` | 规则提交后再分发；按作用域管理订阅、去重、回放与可靠副作用；视图可移除而业务结果不变 |
| 实时游戏设置 | `docs/live-game-settings.md` | 仅 `game.settings.json` 的 `speed`、`palette` 可随资源热更；用 Editor `inspect/preview/patch` 改 |
| 资源图 / 资源组 | `docs/asset-graph.md`、`docs/asset-manager.md` | 命名资源组、共享依赖、增量烘焙、按组选块；GUID 引用不手改 |
| 签名更新与分包 | `docs/bundles.md`、`docs/project-signed-updates.md`、`docs/player-modules.md` | BE4 分块、断点恢复、灰度、回滚；签名绑定 `applicationId`；包内不含密钥 |
| 本地化数据 | `packages/i18n`、`blackengine-i18n` | BCP47、回退链、占位符、复数、热更与覆盖诊断（见包 `README.md`） |

- 事件在模拟 tick 内按确定性顺序产生；不要在事件回调里读墙钟或改动正在遍历的订阅表。
- 配置热更：先校验新版本（结构、范围、引用），失败保留旧版本；同 tick 内不半更新。
- 存档字段变化时优先写迁移，不要在旧档上“尽量解析”。

## 4. 验证

```powershell
wang test tests/BusinessModules.test.wang -j 1
wang test tests/BusinessModules.test.wang -j 1 --native
wang test tests/BusinessSave.test.wang -j 1
wang test tests/BusinessSave.test.wang -j 1 --native
pwsh -NoProfile -File tools/test-live-game-settings.ps1
pwsh -NoProfile -File tools/test-bundle.ps1
pwsh -NoProfile -File tools/test-project-signatures.ps1
pwsh -NoProfile -File tools/test-graph.ps1
```

- 存档测试至少覆盖：往返、损坏拒绝、旧版本迁移、槽位满/轮换、写入失败不毁旧档。
- 独立库测试以其 `README.md` 与 `tests/` 为准，VM 与 native 都跑。

## 5. 常见坑

| 坑 | 修正 |
| --- | --- |
| 读档失败就写回默认值 | 保留原档，报错并让玩家决定 |
| 把临时 UI 状态写进永久存档 | 区分偏好/进度/检查点 |
| 在事件里直接改其他模块状态 | 事件是已发生事实；命令写回规则层 |
| 硬编码数值散落在玩法代码 | 唯一配置源 + 校验；参考 `game-creator` 的复用/配置 |
| 把热更数据当可执行代码 | 线上只更新签名资源与兼容的玩法模块；禁止任意代码加载 |
