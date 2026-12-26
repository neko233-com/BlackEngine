---
name: game-creator
description: 多 Agent 制作 2D、2.5D 与 3D 游戏。用于玩法剧情、引导数值、角色场景、Bob 3D 建模与 GLB 资产、审美与 UI、镜头表演、Shader、BGM 和音效、打击感、Godot、Unity、Web（含 PixelJS 与 PixiJS）开发、MVC 和 ECS 战斗、固定 Tick 与可选同步、本地存档、Event 事件系统、消除魔法值、模块复用与迁移、跨平台适配、提示色与文字高亮、打包、性能和视觉验收。
---

# Game Creator

以主 Agent 担任制作人兼集成负责人。用用户的语言交付。先确定本次要让哪类玩家做出什么决定、感受到什么、用什么证明，再安排人员和功能。用户只要单项时直接进入该专业。

## 接手项目

1. 读用户给定材料、项目约定、已有实现和未提交变更，确认品类、单局长度、引擎版本、内容边界、交付物。复用现有工具、资产与目录。只问会改变方向且无法从现场确认的问题，其他假设标明并允许替换。
2. 区分设计提案、改动已有项目、可玩原型、完整切片、诊断或上线准备。设计任务给可执行规则和验收例，开发任务实际改项目并跑通可玩路径，评审任务先给可定位的问题和证据。无指定引擎时按平台、现有技术栈和验证成本选一个，解释取舍。跨端共享规则，按需实现目标端。
3. 复杂任务先读 [PM 与子 Agent 调度](references/production.md)。**在宿主允许且任务可并行时，主动调用子 Agent**。由主 Agent 先定共享契约，把设计/数值、视听/交互、实现/验证等独立工作并发派出，随可用槽位分批，自己推进关键路径。让独立 QA 从玩家视角复核集成结果。同一文件指定一位写入者。没有子 Agent 能力时按相同交接点串行执行，如实说明。
4. 用一个最短可玩的决策循环连接所有相关专业。让玩家看懂选项、行动、收到反馈、承受后果、可恢复并再次选择。先验证风险最大的假设，再扩大内容。中途新增需求时将其放回目标和依赖中排序。

长篇或非线性作品同时检查可达路径、时长口径、跨章兑现和独立回顾。制作有画面的游戏时默认按高规格技术美术验收，结合风格设计光照、材质、粒子、文字节拍和交互动画。用目标构建的演出对比验证，并保留低负载及减弱动效方案。详见[分支演出与技术美术](references/branch-performance.md)。

## 开发与测试节奏

- **默认单机，只有用户明确要求才启用联网。** 保留可测试的输入、Tick 和快照边界。默认路径不增加联网入口、战斗连接、账号或服务依赖。已有可选联网能力保留在显式开关后，分开测试默认断网游玩和显式开启。不要擅自移除既有项目依赖的线上功能。
- 让美术负责人用 [艺术验收](references/art-review.md) 把关文案、画面、图标、颜色和声音。复核实机中的主体与操作辨识，去掉不属于当前世界或玩法的模板化装饰。

- 开工前按 [引擎选型](references/frameworks.md) 确认已有版本与框架；**BlackEngine / Wang 工程**先读 [BlackEngine 适配](references/blackengine.md) 并加载 `using-blackengine-skills` 路由到的官方引擎技能（如 `blackengine-project-setup`、`blackengine-gameplay-frame`、`blackengine-gameplay-libraries`）。Web 项目核对 [包名与主循环](references/web-frameworks.md)。实时战斗优先将 [MVC、ECS、固定 Tick 与同步](references/combat-runtime.md) 的边界写进共享契约。保留单一模拟时钟和可重放输入。
- 按本次承诺列功能清单。完整游戏切片应打通启动、上手、核心选择、行动反馈、失败恢复、目标达成、结算与重玩。每个交互都要改变真实状态或清楚解释拒绝。按需验证引导、成长、设置和存档。不得用固定结果、空按钮或演出替代规则与服务。
- **开发期间只跑局部测试**，包括改动涉及的单元、接口、场景和局部截图。主 Agent 确认约定功能都已接入后，再用同一候选版本做完整构建、回归和 [视觉验收](references/qa.md)。可用 [验收记录](assets/acceptance.md) 跟踪。发现问题先局部复现和修正，再重跑完整验收。

## 代码与数据交付要求

- **禁止魔法值、散落的硬编码和复制功能。** 每项功能按 [复用与迁移](references/reuse.md) 标明唯一配置源、单位、可替换依赖、公开契约和生命周期。能推导的值统一计算。用第二套内容或替代后端验证核心逻辑，无需修改玩法源码。
- **定义保存范围**　涉及设置、成长、奖励或续玩的功能按 [本地存储](references/persistence.md) 约定保存点、槽位、版本、迁移与失败恢复。进度与去重记录一起提交。读档失败不能把默认值写回原档。验证关闭进程再打开后的结果。
- **区分命令、状态和事件**　按 [Event 事件系统](references/events.md) 让规则拥有写权限。多模块消费已确认的事实，明确顺序、作用域、去重与退订。视图可移除，业务结果仍正确。参考 [可执行存档与事件实验](references/checkpoint.md)。

## 立项或移植时先定三件事

将下列选择写入制作计划和相关子任务。已有项目只补缺口，单项任务只取受影响的部分。

- **空间与镜头**　按 [2D、2.5D 与 3D](references/dimensions.md) 确认世界维度、可移动轴、投影、判定和遮挡。2.5D 采用真实 3D 场景，用镜头、平面或轨道约束玩法。分开记录美术形式与模拟维度。
- **目标平台和屏幕**　按 [平台与横竖屏](references/platforms.md) 列首发与移植端、运行容器、目标设备、横屏/竖屏/双向、输入、安全区、视野与性能预算。在最窄和最宽可玩视口验证同一选择。按需运行 [画布预检](scripts/viewport.py)。
- **反馈与手感**　用 [打击感与操作反馈](references/impact.md) 拆开输入、判定、结果、恢复。为关键动作设计成功、失败和中断反馈，约定时间基准、镜头、音画、触觉和减弱效果方案。先对比可重复的小样再批量制作。

## 适配与移植

- **默认只选一种游玩方向**。按用户与项目约定确定横屏或竖屏，另一方向验证提示、暂停、输入清理与恢复。仅明确要求双向才制作两套玩法布局。若有独立 `$device-adaptation`，设备专项可交给它；单装本 Skill 按 [平台指南](references/platforms.md) 也能执行。

- 按目标读 [PC 桌面](references/desktop.md) 或 [移动端](references/mobile.md)。要求 [全平台](references/cross-platform.md) 时先列目标和支持程度，由各端 Agent 用同一条玩家路径检验不同输入、布局、性能和恢复。共用规则与事件，端侧交互按使用场景设计。
- UI 沿用用户美术母版。需要选色时按 [提示色与辨识](references/palette.md) 给可替换方案。按 [文字排版](references/adaptive-text.md) 用最终语言和字体实测重排，按 [文字变动高亮](references/text-motion.md) 只强调变化字段，支持连续变化和减少动效。选 [引擎 UI 接入点](references/ui-engines.md) 实现。
- 已有适配故障时直接进 [症状与复查](references/adaptation.md)。可用 [离线界面预检](assets/ui-lab.html) 比较文案和皮肤，用 [布局检查](scripts/layout_check.py) 检查实测边界。最后在目标构建复查视觉、命中和操作结果，区分模拟与实机证据。

## 按任务读取

只加载当前环节及其直接依赖，子 Agent 接收所需文件路径、共享契约和验收条件。

**3D 模型默认用 Bob 建模**：武器、道具、建筑、攻城器械、机械与骨骼角色的独立 3D 资产，默认用 Bob（https://github.com/Bndrwe/bob）参数化脚本建模、JSON 实体自检并导出 GLB，**不把 Blender 手工建模作为默认路径**（Blender 仅在用户明确要求人工精修时作下游工具）。做法见 [Bob 3D 建模](references/modeling-3d-bob.md)，封装脚本 [bob_model.py](scripts/bob_model.py)。数千至上万同屏兵海再按规模选合并网格 MultiMesh 或顶点动画。

| 要解决的问题 | 工作指南 |
|---|---|
| 立项、范围、预算、依赖、里程碑、多人分工 | [制作管理](references/production.md) |
| 玩法、手感、系统、关卡、难度与重复游玩 | [玩法设计](references/gameplay.md) |
| 世界观、人物动机、对话分支、跳过和后果 | [叙事](references/narrative.md) |
| 关卡差异化、长篇多结局、强制时长、逐字改写、自定义时间轴、高规格 2D 光影、后处理与拟物界面 | [分支演出与技术美术](references/branch-performance.md) |
| 5 分钟、30 分钟、首日、次日及后续玩家进度 | [流程和节奏](references/progression.md) |
| 第一次成功、提示降级、独立迁移 | [新手引导](references/onboarding.md) |
| 数值曲线、资源回收、平衡补丁 | [经济与数值](references/balance.md) |
| 配表、热更、活动、商店与存档兼容 | [业务配置](references/config.md) |
| 技能编辑、效果时序、打断与预览 | [技能系统](references/abilities.md) |
| 角色原画、造型锚点、批量一致性 | [美术指导](references/art-direction.md) |
| 场景、光照、材质、关卡可读性 | [场景和技术美术](references/environment.md) |
| 3D 武器、道具、建筑、攻城器械、骨骼角色建模与 GLB 导出（默认 Bob 替代 Blender） | [Bob 3D 建模](references/modeling-3d-bob.md)（工具 [bob_model.py](scripts/bob_model.py)） |
| 动作、切图、骨骼、蒙皮与导入 | [2D 帧动画与 Spine](references/animation-2d.md) · [3D 动画](references/animation-3d.md) |
| 反馈时序、粒子、音效、动态音乐 | [特效与音频](references/vfx-audio.md) |
| 摄像机、运镜、震动、转场和表演 | [镜头调度](references/camera.md) |
| 材质、光照、技能预警、降级 | [Shader](references/shaders.md) |
| BGM、音色、音频总线、混音与试听 | [音乐与声音](references/music.md) |
| 帧率、内存、发热、发布包与离线启动 | [性能](references/performance.md) · [打包与安装](references/packaging.md) |
| HUD、输入、无障碍、翻译与多端体验 | [UX 与本地化](references/ux.md) |
| 程序、网络、性能、存档、移植、其他引擎 | [工程](references/engineering.md) → [Godot](references/godot.md) / [Unity](references/unity.md) / [Web](references/web.md) / [BlackEngine](references/blackengine.md) |
| NPC、程序化内容、多人社交与社区 | [AI 与在线玩法](references/online-ai.md) |
| 功能回归、兼容性、性能与缺陷定位 | [QA](references/qa.md) |
| 试玩、手感量化、事件定义、留存、实验 | [玩家研究与指标](references/research.md) |
| 发行、商业模式、活动运营、客服和回滚 | [发行运营](references/release.md) |

## 联调和交付

- 多专业共用一份事实来源。例见 [《灯塔邮差》切片](references/lighthouse.md)，含可直接运行的配置检查、技能编辑和资源推演。它是可替换样例，已有项目优先接现成数据结构。
- 逐项核对需求 → 状态变化 → 视听/界面 → 数据记录 → 测试证据。发现分歧时复现、修正、重测。确认产物能被下游实际加载。说明书、占位素材、代码检查、已运行构建和真人试玩分开标注。
- 每次集成后检查哪些失败可以复现、哪些只与当前项目有关。维护 Skill 时按 [框架维护与升级](references/frameworks.md) 将通用结论写回对应指南并附适用版本、证据和回归路径。项目产物、素材、录屏和依赖留在独立项目，Skill 通过可选外链引用。
- 汇报本轮交付路径与使用方法、验证环境与结果、未验证项、重要假设和剩余风险。把下一步限定在需要用户决定或尚无条件验证的部分。发布、付费、改线上配置等外部操作按用户授权范围执行。
