---
name: blackengine-gameplay-libraries
description: BlackEngine 官方玩法运行时库：背包（Inventory）、掉落表（LootTable）、Buff、任务（Quest）、属性（Stat）、伤害（Damage）、抽卡（DrawCardBox）、状态机（FSM）、补间（Tween）、对话（Dialog）、剧情（Story）、i18n、定时器（Timer）、2D 相机（Camera2D）、场景流程（SceneFlow）、战斗飘字（BattleNumber）与 DialogueManager。用于选库、接入 wang.toml/可选包、配置与验证。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine 官方玩法运行时库

**Related skills:** `blackengine-save-data`、`blackengine-gameplay-frame`、`blackengine-module-development`、`blackengine-testing`。

这些库都是纯 Wang、确定性、无墙钟/无隐式全局状态，JSON 配置 + 校验、事件队列、有界容量。**先找现成库，不要重写。**

## 1. 库一览

| 主题 | 包 / 仓库 | 关键能力 | 文档 |
| --- | --- | --- | --- |
| 背包 | `packages/blackengine-inventory` / `BlackEngine-Inventory` | 物品定义、堆叠槽位、负重、锁定槽、容器转移、带回滚合成、事件日志、JSON 配置 | 包 `README.md` |
| 掉落表 | `blackengine-loottable` / `BlackEngine-LootTable` | 加权条目、确定性 RNG、数量区间、逐条目保底/最低抽取、JSON 配置 | `README.md`、`docs/official-libraries.md` |
| Buff | `blackengine-buff` / `BlackEngine-Buff` | 增益/减益实例、层数、持续时间、来源、事件 | `README.md` |
| 任务 | `blackengine-quest` / `BlackEngine-Quest` | 任务定义、目标进度、状态转换、事件 | `README.md` |
| 属性 | `blackengine-stat` / `BlackEngine-Stat` | 有界定义、基础值、固定/百分比修改器、来源清理、钳制、事件、JSON 配置 | `README.md` |
| 伤害 | `blackengine-damage` / `BlackEngine-Damage` | 物理/魔法/真实伤害、暴击、防御/抗性减免、格挡、可配置规则 | `README.md` |
| 抽卡 | `blackengine-drawcardbox` / `BlackEngine-DrawCardBox` | 加权卡池、单抽/十连保底、UP 歪了必中、重复转碎片、确定性 RNG、历史、JSON 配置 | `README.md` |
| 状态机 | `blackengine-fsm` / `BlackEngine-FSM` | 扁平迁移表、优先级、守卫、超时迁移、预分配事件队列、生命周期监听 | `README.md` |
| 补间 | `packages/blackengine-tween`、`src/animation/Tween.wang`、`BlackEngine-Tween` | 22 种缓动、delay/loop/pingpong、多段链、确定性；`EaseValue` 纯采样零分配 | `docs/tween.md` |
| 对话 | `blackengine-dialog` / `BlackEngine-Dialog` | 打字机、自动推进、条件选项、历史回放、变量条件、事件队列 | `README.md` |
| 对话管理框架 | `packages/BlackEngine-DialogueManager`；独立可选 `packages/BlackEngine-DialogueManager/bridge` | `blackengine.dialogue/1`、条件选项、flags/seen、本地化说话人、快照；桥接准确锁定 Core/Story/Dialog | `docs/dialogue-manager.md` |
| 剧情脚本 | `blackengine-story` / `BlackEngine-Story` | Story233 风格 Markdown DSL、节点图、条件选项、命令分发、delay/video/background | `README.md` |
| 本地化 | `packages/i18n`、`blackengine-i18n` | BCP47、回退链、占位符、复数、消息包热更、字体描述符/区域脚本栈 | 包 `README.md` |
| 定时器 | `blackengine-timer` / `BlackEngine-Timer` | 确定性毫秒定时器、一次/重复、owner 暂停、全局暂停、时间缩放、事件、JSON 配置 | `README.md` |
| 2D 相机 | `blackengine-camera2d` / `BlackEngine-Camera2D` | 整数像素相机、死区跟随、平滑、边界钳制、缩放、确定性震屏、坐标转换、JSON 配置 | `README.md` |
| 场景流程 | `blackengine-sceneflow` / `BlackEngine-SceneFlow` | 场景流程状态与切换 | `README.md` |
| 战斗飘字 | `packages/blackengine-battlenumber` / `BlackEngine-BattleNumber` | 样式表、数值/自定义文本、同单位同层窗合并、暴击升级、欧拉运动、弹跳/淡入淡出、事件、JSON 配置 | `README.md`、`docs/damage-game.md` |
| 音频混音库 | `packages/blackengine-audiomixer` | 见 `blackengine-audio` | `docs/audio-system.md` |

> 库名与目录以 BlackEngine `packages/` 与 `docs/official-libraries.md` 的当前清单为准；表中未列出的模块先查 `packages/` 再决定是否自建。

## 2. 接入方式

- 工程 `wang.toml` 声明依赖（路径或 `git + tag`），例如 `[dependencies]` 下的包条目；不要复制库源码进项目。
- 用 `be package plan <project> <alias...>` 预览依赖增量，再改 `wang.toml` / `wang.lock`；不要手写锁。
- 独立包保持自己的 `README.md`、`wang.toml`、`tests/`；接入后先跑包内测试再改业务。

## 3. 共同模式

- **配置驱动**：条目/规则放在 JSON 资源里，加载时校验结构、范围、重复键与未知字段；非法配置整份拒绝，不半加载。
- **确定性随机**：显式种子；概率/权重用整数或确定算法，不依赖浮点舍入与遍历顺序。
- **事件队列**：通过 `DrainEvents` / 等价接口按产生顺序消费一次；事件不是命令，不要反向修改正在结算的规则。
- **有界容量**：槽位、条目数、记录数有上限；满时返回明确错误码（如 `no_space`、`inventory_full`）。
- **事务**：多步变更（合成、转移、抽卡、结算）失败要回滚到调用前状态。
- **版本与迁移**：配置/存档带版本号，升级写迁移，不覆盖未知字段。

## 4. 选型速查

| 需求 | 先用 |
| --- | --- |
| 物品、槽位、合成、负重 | `blackengine-inventory` |
| 怪物/宝箱掉落、保底 | `blackengine-loottable` |
| 属性与伤害公式 | `blackengine-stat` + `blackengine-damage` |
| 增益/减益计时 | `blackengine-buff`（需要 tick 驱动用 `blackengine-timer`） |
| 任务与进度 | `blackengine-quest` |
| 抽卡保底/卡池 | `blackengine-drawcardbox` |
| 角色/敌人状态机 | `blackengine-fsm`（通用）或 `src/business/Logic.wang`（精简内嵌版） |
| UI 补间/镜头缓动 | `src/animation/Tween.wang` 或 `blackengine-tween` |
| 对话、分支剧情 | `blackengine-dialog` / `BlackEngine-DialogueManager` / `blackengine-story`；需要桥接时使用独立 `bridge` 子包 |
| 多语言文本 | `packages/i18n` |
| 2D 跟随相机、震屏 | `blackengine-camera2d` |
| 伤害飘字 | `blackengine-battlenumber` |

## 5. 验证

```powershell
# 包内测试（在对应包目录）VM 与 native 各跑一次
wang test tests -j 2
wang test tests -j 2 --native
# 文档中出现的专用脚本按对应 README 运行
pwsh -NoProfile -File tools/test-dialogue-manager.ps1
pwsh -NoProfile -File tools/test-damage-game.ps1
pwsh -NoProfile -File tools/test-ui-presets.ps1
```

- 新库接入项目后，至少验证：两条不同配置数据、失败回滚、事件顺序、容量边界。
- 结果只报实际跑过的包与命令；未安装的独立包写“未验证”。

## 6. 反模式

- 把多个库的状态用全局变量串起来；每个库实例显式持有、显式传入。
- 绕过库直接改其内部表；只通过公开 API 与配置。
- 在 UI 层做库存/结算规则；规则在运行时库，UI 只读结果。
- 自己再写一套掉落/抽卡/属性公式而不复用库。
