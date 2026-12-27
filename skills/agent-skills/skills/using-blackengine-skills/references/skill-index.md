# BlackEngine Skills 索引

> 本文件由 `tools/skills.ps1 catalog` 自动生成；修改技能后重跑。核心包 BlackEngine-agent-skills 0.1.0。

## core · BlackEngine 官方核心技能（53）

| 技能 | 说明 |
| --- | --- |
| `blackengine-android` | BlackEngine Android 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。 |
| `blackengine-art-spec` | BlackEngine 美术资源规范与尺寸大纲：命名 img_{业务模块}_{uid}（拼 Prefab 的部件）、bg_{业务模块}_{uid}.png（背景）、icon_{业务模块}_{uid}.png（动态加载资源）；强制维护工程级美术尺寸规范大纲（ART_SPEC.md + art.spec.json），覆盖尺寸档位、目录/格式、九宫格与锚点、透明与安全边、PSD→Prefab、图集/压缩、GUID 与外包验收，避免随意出资源。用于制作、外包、导入、评审任何 2D/UI/图标/背景/贴图资产。 |
| `blackengine-audio` | BlackEngine 音频：确定性定点 PCM 混音器（AudioSystem/Mixer）、多路 PCM 输入与混音（Duplex，48 kHz 单声道 PCM16 十毫秒块）、AudioMixer 库、WAV 与波形预览、语音队列/按键讲话/多人语音（TeamVoice）。用于音效、BGM、混音总线、语音与音频诊断。 |
| `blackengine-audio-spec` | BlackEngine 音频资源规范与外包配置：bgm_（背景音乐）、voice_（人声）、sfx_（音效）三类前缀与命名，默认统一 mp3 兼容；3 类音频各对应 1 张配置表（data/audio/bgm.json、voice.json、sfx.json）；Demo 禁止用电子合成音/程序 beep 代替真实音频，必须用配置表 id 占位；每条备注使用画面与场地便于外包音频；完成后打勾 [x] 仅备注为完成。用于音频制作、占位、外包、加载与验收。 |
| `blackengine-code-review` | 按 BlackEngine 红线审查 Wang 代码、引擎模块与技能改动：命名与版本、确定性与定点、所有权与容量、错误处理（禁止静默降级）、VM+native 测试证据、docs/interface-lock 同步、热路径分配、平台结论与密钥安全、桌面发行清单。用于 PR / diff 审查与提交前自检。 |
| `blackengine-debugging` | 诊断与修复 BlackEngine 故障：Preview conflict 与修订冲突、E_BORROW_ESCAPE、outside_scope / cacheVerified、engine source required、模块裁切失败、Player 构建/导出失败、WebGPU/小游戏/Android/iOS 平台边界错误、工具链解析与常见退出码（0/2/3）。用于报错定位、失败复现与收集证据。 |
| `blackengine-design-grill` | 动手写新系统前先用成组问题把设计定案：先定范围，再逐轮提出最多 4 个带推荐答案的问题（宿主支持时用交互提问），记录“已定案”表格；随后给出架构方案与取舍、实施步骤和验收标准。用于需求模糊、跨系统架构决策或玩法立项。 |
| `blackengine-douyin-minigame` | BlackEngine 抖音小游戏平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。 |
| `blackengine-editor-agent` | 通过 BlackEngine Editor CLI 的 inspect / preview / patch 安全修改场景、游戏设置与 Prefab，理解 revision / --expect / --expect-next 冲突协议、批量 --edits、agent 工具面（be agent tools/resources/call/batch/pack）与查询脚本 read-scene/read-graph。用于 Agent 编辑工程、定位节点、批量改场景或处理 Preview conflict。 |
| `blackengine-gameplay-frame` | 开发 BlackEngine GPU 实战玩法工程：2D 生存竞技场与 3D 浮空遗迹、gameplay.wang、Session 帧接口 v2（FrameApiVersion=2、frame/sprites 原位更新 poses/info/batch）、输入位掩码、Live 资源热更、模块打包（modules init/plan/build/verify）。用于玩法循环、Frame API 升级、GPU 工程构建。 |
| `blackengine-gameplay-libraries` | BlackEngine 官方玩法运行时库：背包（Inventory）、掉落表（LootTable）、Buff、任务（Quest）、属性（Stat）、伤害（Damage）、抽卡（DrawCardBox）、状态机（FSM）、补间（Tween）、对话（Dialog）、剧情（Story）、i18n、定时器（Timer）、2D 相机（Camera2D）、场景流程（SceneFlow）、战斗飘字（BattleNumber）与 DialogueManager。用于选库、接入 wang.toml/可选包、配置与验证。 |
| `blackengine-input` | BlackEngine 输入系统：动作映射与路由（src/input/Actions.wang）、键鼠与手柄（gamepad.settings.json 改键、18 输入位）、触摸/手势框架（touch-framework：Tap/Swipe/Drag/Pinch/Rotate/摇杆/命中区域）、输入缓冲与回放（InputLog、native-input）。用于输入绑定、改键、触控适配、输入确定性验证。 |
| `blackengine-ios` | BlackEngine iOS 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。 |
| `blackengine-linux` | BlackEngine Linux 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。 |
| `blackengine-macos` | BlackEngine macOS 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。 |
| `blackengine-mentor` | 边做边教的 BlackEngine/Wang 导师模式：先加载匹配的领域技能，再按“概念 → 工程/CLI 设置 → 带注释示例 → 验证命令 → 下一步”五拍讲解，帮助用户理解而不是只交代码。触发词：教我、带我学、一步步讲、边做边解释、我不懂原理。 |
| `blackengine-module-development` | 开发并集成 BlackEngine 官方模块/包/独立仓库：仓库结构（README/README-CN、LICENSE、wang.toml、src、tests、tools、tags.csv）、模块元数据、纯 Wang CLI + pwsh 薄入口、测试双端、跨平台构建、BlackEngine 集成点（packages/、可选包、platforms/、sdk-repos.json、plugin-tags、桌面发行清单与 interface-lock）。用于新增官方库、模块或技能模块。 |
| `blackengine-optimization` | BlackEngine 性能优化：性能档位与 DeviceCaps（低/中/高/极致）、帧预算测量、内容寻址增量构建缓存、并行构建、模块裁切（modules plan/verify）、热路径零分配、合批与 SoA 池、Profiler/调试器入口与前后对比证据。用于性能问题定位、预算超限、构建变慢或产物体积裁剪。 |
| `blackengine-physics` | BlackEngine 定点物理：共享 physics_core（固定 tick、接触流形、定点材料、Solver、NetSync）、Physics2D（圆 + OBB、顺序冲量、休眠、射线、弹道）与 Physics3D（Q20 定点刚体、碰撞、关节、事件），以及 wang-fixed / wang-spatial 与空间索引。用于 2D/3D 物理、碰撞、射线、确定性模拟。 |
| `blackengine-platform-export` | 导出与发布 BlackEngine 工程：Windows（WGL/D3D12）、Android（APK/AAB）、iOS 源码导出、Web WebGPU、微信/抖音/TapTap 小游戏；平台模块（platforms/<id>/module.json、platform-skills 覆盖、platformModules 开关、生命周期回调）、签名更新（BE4/applicationId）、SDK 宏（SDK_*）与本地 CDN。用于打包、平台能力确认、发布与更新。 |
| `blackengine-project-setup` | 创建、检查并理解 BlackEngine 工程：模板（demo2d/demo3d）、blackengine.project.json、player.settings.json 身份、game.settings.json、目录结构、Check/Test/Build/Play 命令与工具链解析。用于新建工程、接手工程、改工程配置或准备构建环境。 |
| `blackengine-rendering` | BlackEngine 渲染与图形：软件光栅参考、D3D12/WGL/Vulkan/Metal/WebGPU 后端边界、3D 场景与材质、PBR 数学库、NPR/PBR 模板、SRP 构建流水线、RenderGraph、PostFX、后处理卷、Wang Shader（*.wshader/wsc）、ShaderGraph、2D Shader、粒子/VFX、VirtualGeometry 与性能档位。用于材质、Shader、后处理、渲染管线与画面验收。 |
| `blackengine-save-data` | BlackEngine 存档与数据：SaveSystem（JSON 槽位、校验和、版本迁移、自动存档轮换、容量）、src/business 二方服务（Modules/Events/Save/Locale/Dialogue/Logic，默认关闭按需开启）、业务数据与配置热更、业务事件总线、资源图与签名更新（BE4）、实时游戏设置（speed/palette）。用于存档、配置表、事件、数据版本迁移与热更数据。 |
| `blackengine-taptap-minigame` | BlackEngine TapTap 小游戏平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。 / Built-in TapTap mini-game platform skill. |
| `blackengine-testing` | BlackEngine 测试与验收：wang check、@Test 单元（VM 与 --native 双跑）、templates.ps1 Check/Replay/Test、be test/dev/impact、tools/test-*.ps1 定向回归、构建与安装读回、证据记录与未验证项声明。用于验证改动、补回归测试、写验收报告。 |
| `blackengine-ui` | 开发 BlackEngine UI 框架（Canvas、锚点/偏移、HBox/VBox 布局组、字形缓存、命中检测、脏标记合批、虚拟列表），使用 ui-presets 预设（小地图、状态条、背包）、动态字体与 i18n，做 UI 验证与 canvas 截图验收。用于 HUD、菜单、背包界面、文字与本地化。 |
| `blackengine-wang-patterns` | 编写 BlackEngine 与 Wang 源码的惯例：PascalCase 公共 API、@Version、严格所有权、定点与确定性、无全局可变状态、热路径零分配、显式错误、@Test 双端测试与命名规则。用于新增/重构 Wang 模块、修确定性或所有权错误、写测试。 |
| `blackengine-web` | BlackEngine Web 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。 |
| `blackengine-wechat-minigame` | BlackEngine 微信小游戏平台模块内置技能；平台模块激活时自动加载，可被项目 platform-skills/wechat-minigame/SKILL.md 覆盖。 |
| `blackengine-windows` | BlackEngine Windows 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。 |
| `caveman` | Ultra-compressed communication mode. Cuts token usage ~75% by speaking like caveman while keeping full technical accuracy. Supports intensity levels: lite, full (default), ultra, wenyan-lite, wenyan-full, wenyan-ultra. Use when user says "caveman mode", "talk like caveman", "use caveman", "less tokens", "be brief", or invokes /caveman. Also auto-triggers when token efficiency is requested. |
| `caveman-commit` | Ultra-compressed commit message generator. Cuts noise from commit messages while preserving intent and reasoning. Conventional Commits format. Subject ≤50 chars, body only when "why" isn't obvious. Use when user says "write a commit", "commit message", "generate commit", "/commit", or invokes /caveman-commit. Auto-triggers when staging changes. |
| `caveman-compress` | Compress natural language memory files (CLAUDE.md, todos, preferences) into caveman format to save input tokens. Preserves all technical substance, code, URLs, and structure. Compressed version overwrites the original file. Human-readable backup saved as FILE.original.md. Trigger: /caveman-compress <filepath> or "compress memory file" |
| `caveman-help` | Quick-reference card for all caveman modes, skills, and commands. One-shot display, not a persistent mode. Trigger: /caveman-help, "caveman help", "what caveman commands", "how do I use caveman". |
| `caveman-review` | Ultra-compressed code review comments. Cuts noise from PR feedback while preserving the actionable signal. Each comment is one line: location, problem, fix. Use when user says "review this PR", "code review", "review the diff", "/review", or invokes /caveman-review. Auto-triggers when reviewing pull requests. |
| `chinese-game-copy` | 为中文游戏 UI、HUD、道具、稀有度、任务与对白写作和审校。用于减少模板腔、装饰性中点、零填充序号和冗余标签，让信息靠短句与视觉层级表达。 |
| `device-adaptation` | 为游戏或交互应用实施和验收设备适配，处理 PC 多屏与缩放、移动端单一方向、折叠屏分区、刘海与手势安全区、分屏窗口、输入漂移、遮挡和切换恢复。用于设备移植、跨端布局、触控或旋转故障，不负责游戏内容设计。 |
| `game-creator` | 多 Agent 制作 2D、2.5D 与 3D 游戏。用于玩法剧情、引导数值、角色场景、Bob 3D 建模与 GLB 资产、审美与 UI、镜头表演、Shader、BGM 和音效、打击感、Godot、Unity、Web（含 PixelJS 与 PixiJS）开发、MVC 和 ECS 战斗、固定 Tick 与可选同步、本地存档、Event 事件系统、消除魔法值、模块复用与迁移、跨平台适配、提示色与文字高亮、打包、性能和视觉验收。 |
| `pm-animation` | 拆解骨骼动作、循环片段、根运动、动画事件和状态过渡的制作与验收任务。 |
| `pm-art` | 为二维、三维和材质资产制定交付规范，组织导入检查、资源标签与美术验收。 |
| `pm-audio` | 组织音乐、音效、配音和语音轨的素材交接、混音验收、监听权限及音频资源标记。 |
| `pm-backend` | 拆解后端接口契约、状态一致性和兼容迁移任务，适用于服务联调、数据变更与故障恢复排期。 |
| `pm-cinematic` | 把剧情节拍拆成可执行的过场镜头表，核对摄影机运动、镜头连续性、对白和交互恢复。 |
| `pm-code` | 组织游戏程序、引擎模块和工具链的实现与验证，适用于模块边界、确定性、性能及资源生命周期评审。 |
| `pm-coordinator` | 用 BlackEngine PM 的 --agent 查询协调多模型和跨岗位任务，核对交付物，处理旧版改向、冲突重试与历史保留。 |
| `pm-design` | 将玩法想法转为可验收的规则、数值边界和策划任务，适用于功能拆解、规则变更与跨岗位评审。 |
| `pm-frontend` | 规划和验收前端界面状态、交互、响应式布局与接口联调，适用于窗口、表单和玩家界面任务。 |
| `pm-publishing` | 按平台、地区和语言核对商店条目、上架素材、渠道版本映射及审核准备情况。 |
| `pm-pv` | 组织游戏宣传片的卖点证据、时间线剪辑、字幕音轨和多渠道画幅版本，并标记项目内样片。 |
| `pm-qa` | 根据变更风险设计测试矩阵、记录可复现缺陷并编排回归和验收任务。 |
| `pm-release` | 整理版本冻结范围、构建来源、回归结果和恢复条件，形成内部发布评审材料与阻断清单。 |
| `using-blackengine-skills` | BlackEngine 官方引擎技能入口与路由。用于任何 BlackEngine 或 Wang 游戏/引擎任务：判断该加载哪个官方引擎技能、专家团子 Agent 如何分工、各种 Agent 宿主怎么调用技能与工具。新系统先在这里选技能，再读项目现有代码。 |
| `vbuilder` | Model, inspect, boolean-edit, convert, render, and export 3D parts and scenes with vbuilder, a pure Wang 3D modeling engine with its own agent-friendly pipe language, headless CLI and native GUI (Blender alternative). Use for solid parts, mechanical/print models, product-style previews, GLB/OBJ/STL assets for BlackEngine or game engines, or replacing Blender in a BlackEngine workflow. |

## godot-prompter · GodotPrompter · Godot 4.x 专家技能包（可选参考）（59）

| 技能 | 说明 |
| --- | --- |
| `2d-essentials` | Use when working with 2D-specific systems — TileMaps, parallax scrolling, 2D lights and shadows, canvas layers, particles 2D, custom drawing, and 2D meshes in Godot 4.3+ |
| `3d-essentials` | Use when working with 3D-specific systems — materials, lighting, shadows, environment, global illumination, fog, LOD, occlusion culling, and decals in Godot 4.3+ |
| `ability-system` | Use when building or replacing an ability system — abilities with cost/cooldown, buffs/debuffs, stat modifiers, and gameplay tags. Not for extending an existing one |
| `addon-development` | Use when creating Godot editor plugins — EditorPlugin, @tool scripts, custom inspectors, and dock panels |
| `ai-navigation` | Use when implementing AI movement — NavigationAgent2D/3D, steering behaviors, behavior trees, and patrol patterns |
| `animation-system` | Use when implementing animations — AnimationPlayer, AnimationTree, blend trees, state machines, sprite animation, and code-driven animation |
| `assets-pipeline` | Use when importing and managing assets — image compression, 3D scene import, audio formats, resource formats, and import configuration |
| `audio-system` | Use when implementing audio — audio buses, AudioStreamPlayer, spatial audio, music management, SFX pooling, and dynamic mixing |
| `beehave` | Use when using the Beehave addon — pure-GDScript behavior trees with composites, decorators, leaves, a blackboard, and a visual runtime debugger |
| `camera-system` | Use when implementing cameras — smooth follow, screen shake, camera zones, and transitions for 2D and 3D |
| `component-system` | Use when building reusable node components — composition patterns, component communication, and interface design |
| `csharp-godot` | Use when working with C# in Godot — conventions, GodotSharp API differences from GDScript, project setup, and interop |
| `csharp-signals` | Use when implementing signals in C# — [Signal] delegates, EmitSignal patterns, and async signal awaiting. Triggers on declaring, emitting, connecting, or awaiting a signal from a C# script, and on a signal crossing between C# and GDScript in either direction. |
| `dedicated-server` | Use when building dedicated servers — headless export, server architecture, lobby management, and deployment |
| `dependency-injection` | Use when choosing how systems get their dependencies — autoloads, service locators, @export injection, and scene injection patterns |
| `dialogue-manager` | Use when using the Dialogue Manager addon — .dialogue files with cues, responses, conditions and mutations, runtime balloons, actionable nodes, and C# support |
| `dialogue-system` | Use when building or replacing a dialogue system without an addon — branching data, conditions, and UI presentation. Not for extending an existing one |
| `event-bus` | Use when setting up decoupled node communication — a global EventBus autoload with typed signals. Not for adding signals to an existing bus |
| `export-pipeline` | Use when exporting and distributing Godot games — export presets, platform settings, CI/CD with GitHub Actions |
| `gdextension` | Use when building native extensions for Godot — godot-cpp (C++) or gdext (Rust), binding classes, building, and GDScript/C# interop |
| `gdscript-advanced` | Use when writing production-grade GDScript — performance idioms, metaprogramming, @tool lifecycle, async pitfalls, and signal/Callable trade-offs |
| `gdscript-patterns` | Use when writing GDScript — static typing, await/coroutines, lambdas, match patterns, export annotations, inner classes, and common idioms |
| `godot-brainstorming` | Use when designing a new Godot feature or system — scene tree, node choice, and architecture decisions. Not for non-Godot work or changes to existing code |
| `godot-code-review` | Use when reviewing GDScript or C# Godot code — checklist of best practices, common anti-patterns, and Godot-specific pitfalls. Triggers on "review this script", "check my code", "any issues with this", "what's wrong with this code", including a short pasted snippet. |
| `godot-debugging` | Use when debugging Godot projects — remote debugger, print techniques, signal tracing, common error patterns and fixes |
| `godot-grill` | Use when a new Godot system or feature has open design decisions — asks them in batched rounds, each with a recommended answer, and records them before any design or code. Triggers on "grill me", "ask me first", "question me on the design", "what do I need to decide before building". Not for choosing nodes or APIs, bug fixes, or non-Godot work. |
| `godot-mentor` | Use when the user wants to learn Godot while building — teaching mode that explains the concept, the editor setup, and what to verify, instead of just delivering code. Triggers on "teach me", "explain as we go", "I'm learning Godot", "guide me", "walk me through", "help me understand". |
| `godot-optimization` | Use when optimizing Godot games — profiler, draw calls, physics tuning, memory management, and common bottlenecks |
| `godot-project-setup` | Use when creating a new Godot 4.x project — scaffolds recommended directory structure, project settings, autoloads, and .gitignore |
| `godot-testing` | Use when writing tests for Godot projects — TDD workflow with GUT and gdUnit4, covers both GDScript and C# |
| `godot-ui` | Use when building user interfaces — Control nodes, themes, anchors, containers, and layout patterns |
| `hud-system` | Use when building in-game HUDs — health bars, score displays, minimap, notifications, and damage numbers |
| `input-handling` | Use when implementing input — InputEvent system, Input Map actions, controllers/gamepads, mouse/touch, action rebinding, and input architecture |
| `inventory-system` | Use when building or replacing an inventory system — Resource-based items, slots, stacking, and UI binding. Not for extending an existing one |
| `limboai` | Use when using the LimboAI addon — behavior trees and hierarchical state machines (C++ GDExtension) with a visual editor, BTTask subclassing, and a blackboard |
| `localization` | Use when implementing localization (i18n/l10n) — TranslationServer, CSV/PO translation files, locale switching, RTL support, and pluralization in Godot 4.3+ |
| `math-essentials` | Use when implementing game math — vectors, transforms, interpolation, curves, random number generation, and common geometric recipes |
| `mobile-development` | Use when targeting Android/iOS — export and signing, permissions, plugins, in-app purchases, ads, app lifecycle, device features, and mobile performance |
| `multiplayer-basics` | Use when implementing multiplayer — MultiplayerAPI, ENet/WebSocket peers, RPCs, and authority model |
| `multiplayer-sync` | Use when synchronizing multiplayer state — MultiplayerSynchronizer, interpolation, prediction, and lag compensation |
| `multithreading` | Use when running work off the main thread — WorkerThreadPool, Thread/Mutex/Semaphore, call_deferred, thread-safe scene access, and threaded resource loading |
| `particles-vfx` | Use when implementing particle effects — GPUParticles2D/3D, ParticleProcessMaterial, emission shapes, subemitters, trails, attractors, collision, and common VFX recipes |
| `phantom-camera` | Use when using the Phantom Camera addon — PhantomCamera2D/3D with priority-based switching, follow and look-at modes, and tween transitions |
| `physics-system` | Use when working with physics bodies, collision shapes, raycasting, areas, rigid bodies, ragdolls, soft bodies, Jolt physics, and physics interpolation in Godot 4.3+ |
| `player-controller` | Use when building player movement — CharacterBody2D/3D patterns, movement physics, and common movement recipes |
| `popochiu` | Use when using the Popochiu addon — point-and-click adventure framework with rooms, characters, props/hotspots, inventory, dialog trees, and a command-based GUI |
| `procedural-generation` | Use when implementing procedural generation — noise-based terrain, BSP dungeons, cellular automata caves, wave function collapse, and seeded randomness in Godot 4.3+ |
| `rendering-pipeline` | Use when choosing a renderer or planning a project's look and frame budget — renderer per platform, lighting strategy and light limits, anti-aliasing, 3D resolution scaling (FSR, MetalFX), SubViewports and render targets, shader stutter, graphics settings menus, and rendering stats |
| `resource-pattern` | Use when creating data containers in Godot — custom Resources for configuration, items, stats, and editor integration |
| `responsive-ui` | Use when handling multiple resolutions — stretch modes, aspect ratios, DPI scaling, and mobile/desktop adaptation |
| `save-load` | Use when building or replacing a save/load system — ConfigFile, JSON, Resource serialization, and save game architecture |
| `scene-organization` | Use when designing scene tree structure — composition vs inheritance, when to split scenes, node hierarchy patterns |
| `shader-basics` | Use when implementing shaders — Godot shader language, visual shaders, common visual recipes, and post-processing effects |
| `state-machine` | Use when building a state machine or refactoring logic into one — enum, node, and resource-based FSM patterns with trade-offs. Not for adding states to an existing one |
| `tween-animation` | Use when implementing tweens — property animation, method tweening, chaining, parallel sequences, easing, and common UI/gameplay motion recipes |
| `using-godot-prompter` | Bootstrap skill — establishes how to find and use GodotPrompter skills, with platform-specific tool mapping |
| `web-export` | Use when shipping a Godot game to the browser — Web export preset options, threads vs no-threads and COOP/COEP headers, hosting on itch.io or your own server, PWA, JavaScriptBridge, user:// persistence, audio and input limits, and load size |
| `web-services` | Use when a Godot game calls a web server — HTTPRequest, downloads, REST/JSON APIs, auth headers, WebSocketPeer clients, TLS, retries, and keeping secrets out of the build. Not for game networking/RPCs (multiplayer-basics) or browser export (web-export) |
| `xr-development` | Use when building VR/AR/XR applications — OpenXR setup, XROrigin3D, hand tracking, controllers, passthrough, and Meta Quest deployment in Godot 4.3+ |

