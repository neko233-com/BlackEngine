# 按引擎选择架构与框架

新立项、移植、替换框架或新增联机能力时读取。先看仓库中的工程描述、包清单、锁文件、运行时与目标构建。已有工程优先复用能通过验收的模块。浏览器原生开发另读 [Web 框架选型](web-frameworks.md)，由编辑器导出 Web 则保留原引擎的生命周期，再做 [浏览器验收](web.md)。

## 先选最小可证明的方案

| 目标 | 首选起点 | 什么证据会改变选择 |
|---|---|---|
| 2D 横版、独立小队、编辑器内做关卡 | Godot 场景、Resource、信号，GDScript 快速迭代 | 现有美术导入、语言、移动端或导出依赖不匹配，先在真实构建中试一个资产 |
| 2.5D 或 3D，多端构建、既有 C# 工具链 | Unity 场景与 Prefab、普通 C# 规则层、ScriptableObject 配置 | 大量同类实体成为 CPU 瓶颈再评估 Entities，先比较一条热点路径的总成本 |
| TypeScript 团队、小游戏包体与资产分包 | Cocos Creator 场景、组件、Asset Bundle | 目标容器的首包、冷启动或插件能力受限，先把首关打进真机包 |
| 三维动作、大量角色能力、已有客户端与服务端复制需求 | Unreal Gameplay Framework，按需选 Gameplay Ability System | 单一简单互动先做 ActorComponent，对照需要的效果叠加、预测、回滚与维护成本 |
| 浏览器直接打开、需要同语言无画面模拟 | [按视图选择 Web 渲染层](web-frameworks.md)，独立 TypeScript 规则包 | 场景编辑、资源流水线或物理是主要成本时，先评估全功能引擎及导出限制 |

选型时写明 **沿用项、首选与理由、备选与切换条件、未知项、验证成本**。用同一输入、场景和设备对比首帧可操作时间、稳定帧时间、包体、重进后资源、制作第二个技能的改动范围。框架名和下文版本用于定位文档，实际兼容性以项目锁定版本及测试为准。

## 共用一次真实交互

将 MVC 用在应用边界，在需要复放和同步的战斗 Model 内组织 ECS。Controller 将键鼠、手柄、触控映射为移动轴和离散命令。Model 只处理实体 ID、组件数据、配置、随机状态与按固定顺序执行的系统。View 根据快照更新实例，消费一次性反馈。小型项目可用按 ID 分组的组件表，不需要先引入大型 ECS 包。

1. 用一项有前摇、有效段、后摇、冷却的 [技能](abilities.md) 打通配置、输入、状态和表现。把命中列表与取消规则也写入规则层。用同一时间基准核对动画接触点，低帧率跨过多个 Tick 时逐步收集反馈。
2. 选一个模拟时钟。例，30 Hz 规则运行于 60 Hz 固定物理时钟时，每两个物理步推进一次规则，记录输入如何积累。若频率不能整除，用时间余量累计或重新确定驱动频率。渲染、物理、网络各自的帧号分开记录。
3. 离线由本地推进。权威联网模式由服务端验证并推进，客户端消费有序快照。若做预测，隔离预测状态、保留未确认输入，定义纠正与表现去重。引擎物理参与判定时明确由哪一端确认接触，避免将独立物理世界默认视为逐帧一致。
4. 换场景时断开输入、计时器、网络订阅与表现池，检查旧回调不会影响下一局。开发中只复测改动相关的规则和接入点。约定功能全部完成后再执行完整回归和 [视觉验收](qa.md)。

## Godot 4

- 一个场景级 Node 持有本局 Session，Resource 存定义，独立数据对象持有运行状态。输入事件先排队。需要物理空间查询时在 [`_physics_process`](https://docs.godotengine.org/en/stable/tutorials/scripting/idle_and_physics_processing.html) 消费，`_process` 更新相机与表现。关卡退出时解除外部信号连接。避免每个角色节点各自推进世界。
- 同构 Godot 客户端与服务端可评估 [高层多人 API](https://docs.godotengine.org/en/stable/tutorials/networking/high_level_multiplayer.html)。使用独立后端时先明确双方能共同实现的传输与消息契约。简单规则可用 [Godot 无头夹具](godot.md)，需要测试发现、断言与报告时评估与项目 Godot 版本匹配的 [GUT](https://github.com/bitwes/Gut)。
- 局部验收时用两个同源场景实例，改一个实例的生命值，再重新加载。其他实例和定义资产应保持不变。

## Unity

- 让一个入口组件创建 Session。输入回调保存动作边沿，普通 C# 系统结算。若选 [FixedUpdate](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/MonoBehaviour.FixedUpdate.html) 作驱动，核对项目步长和时间缩放；一个画面帧可能对应零次或多次固定更新。按实体 ID 绑定 GameObject，LateUpdate 处理跟随镜头。复测对象池回收后的订阅和动画事件。
- GameObject 项目可先评估 [Netcode for GameObjects](https://docs.unity3d.com/Packages/com.unity.netcode.gameobjects@2.4/manual/index.html)。需要数据导向批处理时先试 [Entities](https://docs.unity3d.com/Packages/com.unity.entities@1.3/manual/index.html) 的一个系统。迁移前测数据转换、同步、调试与构建成本。已有网络框架时优先接入现有所有权和复制规则，避免重复同步。
- 通过 [EditMode / PlayMode](unity.md) 分别检查纯规则与真实 Prefab 的一次施放。验证在暂停、输入排队、场景重载和关闭 Domain Reload 后，仍只扣费一次。

## Cocos Creator 3.8

- 用普通 TypeScript 包维护战斗和协议，独立运行时不导入 `cc`。按 [组件生命周期](https://docs.cocos.com/creator/3.8/manual/en/scripting/life-cycle-callbacks.html) 在 `onEnable/onDisable` 配对绑定和释放输入，`update(dt)` 累积秒数推进本地规则，`lateUpdate` 同步相机与节点。节点回池时清理临时特效、上一实体 ID 与回调。
- 按首关和后续内容切 [Asset Bundle](https://docs.cocos.com/creator/3.8/manual/en/asset/bundle.html)，记录共享依赖所有者。异步回调核对当前场景代次，按 [资源释放策略](https://docs.cocos.com/creator/3.8/manual/en/asset/release-manager.html) 平衡引用。先测同一套配置在网页与目标小游戏中的资源路径、冷缓存分包、触摸和后台恢复。

## Unreal Engine 5

- 按 [Gameplay Framework](https://dev.epicgames.com/documentation/en-us/unreal-engine/gameplay-framework-in-unreal-engine) 将玩家意图放在控制端，服务端 GameMode 管本局规则，GameState 向客户端提供共享状态。Pawn 处理场景交互，UI 从授权状态读取显示信息。单独区分本地暂停菜单与联网模拟是否继续。
- 物理查询有先后依赖时明确 [Tick Group 与依赖](https://dev.epicgames.com/documentation/en-us/unreal-engine/actor-ticking-in-unreal-engine)。Actor Tick 提供逐帧更新，固定战斗步长按项目时钟单独安排。已有 [GAS](https://dev.epicgames.com/documentation/en-us/unreal-engine/gameplay-ability-system-for-unreal-engine) 时用 Ability、Effect、Tag 与 Gameplay Cue 分配施放、数值、限制与表现。确定唯一结算者，避免外部 ECS 再扣一次。至少验证服务端拒绝、取消和连续触发时的状态与表现。

## 维护与升级

每次接手新引擎、升级版本或发现真实集成失败，先记录 `引擎/包及精确版本、目标与构建、症状、最短复现、旧行为、新行为、证据、回退办法`。在维护 Skill 的任务中，把可复用结论写到对应指南并保留官方链接与适用范围，能稳定复现的失效点加局部用例。纯游戏项目中的个例留在项目。分开记录“文档核对”“本地执行”“真机验证”。遇到新旧版本分歧保留各自路径，未确认兼容性前沿用已有锁文件。
