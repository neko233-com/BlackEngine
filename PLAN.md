# BlackEngine PLAN（2026-12-11）

## 0.4.2 安装版项目开发

- [x] 从 [Full 解压目录](docs/desktop-distribution.md#042-离线安装包复验)离线创建和检查 2D、3D 工程，验收 GLB 改名与 GUID、可选库规划、WBC 高档裁切与错误候选拒绝。
- [x] [编辑器](editor/docs/agent-local-edit.md)可校验输出摘要。单节点多字段只检查最终层级。CLI 在调用前拒绝畸形 JSON。
- [x] [模板帧接口 v2](docs/frame-api.md)通过 VM、原生入口与 Web 目标 WBC 检查，2D 为 37/37，3D 为 84/84。2D 飘字与事件分支 VM/native 各 14 项，独立 WBC 编入 63/63。
- [ ] 旧 WValue 宿主的 v2 导出、正式 Framework233 原仓联调、Arcade 审核素材与真实 Windows/Linux 宿主仍未验收。未将本地可选库候选升级为正式标签。

## 0.4.1 场景编辑

- [x] [批量预览与提交](docs/agent-cli.md#一次修改多个场景节点)支持 64 个节点。先验证完整候选并保留局部变换和未编辑源字段。单节点和设置读取均核对显式版本。
- [x] 在真实原生入口验证 6 组读取与 47 节点场景的双节点操作，完成[旧工程升级](docs/desktop-distribution.md#041-升级复验)。Windows 与 Linux 原生二进制仍待所在宿主验收。

## 0.4.0 桌面交付

- [x] 在 macOS arm64 验证[九应用 Full 包](docs/desktop-distribution.md#m4-桌面验收)。清洁源码产出的 Editor 和 AgentCli 与 ZIP 内程序逐字节一致。随包编译器对应 [Wang 7d7f4a0](https://github.com/neko233-com/wang-mig/commit/7d7f4a07fc5cff40afc58028ca2d2ea3947282f3)。
- [x] [Agent 局部编辑](docs/agent-cli.md)支持分页查询、稳定节点、预览、版本校验及冲突拒绝。原生 AgentCli 的 61 个模块通过严格检查。离线包可拼装 Prefab、撤销、重做。
- [x] 本批 VM 和原生增量验证各通过资产管理 9 项、组件 8 项、虚拟相机 17 项、Prefab 15 项。覆盖实例隔离、网格等长替换、空引用释放、重复覆盖和时间线快照。回放抽查 480 tick 的轨迹为 `1367817846`，终态 `28441775`，手牌抽查覆盖召唤后由棋子攻击。
- [ ] 分别完成 Windows 与 Linux 原生包、Windows 长路径实机、macOS 开发者签名与公证、交互窗口、实体手柄和显示延迟验收。发布范围不包括用户角色、其他第三方素材包及其截图。

## 定位

纯 Wang 游戏引擎；对标 Unity 7 URP，但摒弃 Unity 历史包袱：
0 GC（无 `gc.collect`）、PascalCase 内置 key（无别名）、定点模拟、组件化、热重载、agent CLI（引擎内置工具面）/skills、多平台分发。

## 2026-12-22 · 3D ACT、2D 与 UI 共用生产门槛

- **P1 动作与骨骼**。`Animator` 和 `Timeline` 的严格所有权诊断分别从 94、25 降到 0。默认玩家使用[原创全身 GLB](examples/ChronoArena/FullBody.md)的 29 个关节和 9 段动作。跑步、三段连招、停顿缓存、闪避、弹反追击、动作混合、武器轨迹与投影有 VM、原生及 M4 HD 证据。旧 480 步哈希 28441775，零掉步。[程序化持剑手](examples/ChronoArena/WeaponArm.md) 保留为 `play -Rigged` 对照。
- **P1 角色资源和绘制**。`be asset gltf … --skinned` 与玩家共用 [GLB 上传前检查](docs/gltf-import.md#蒙皮-glb-预检)。[SkinnedMeshRenderer](packages/skinned-mesh/README.md) 复用网格和贴图，分批上传每个角色的关节矩阵，支持默认材质和项目自有着色器。M4 HD 小样本验证分批像素一致、错误窗口拒绝释放和重入。当前范围为一个 skin、每顶点四权重和不透明基色。实体输入、持续刷新、其他平台和完整 PBR 待验。

- **手牌主体动作与键鼠接续**。[SOLAR 金龙](examples/HandCanvas/README.md#金龙特写) 已在 M4 HD 检查视线、双须、分叉吐息和锦鲤遮挡，首尾 CRC32 均为 3218721088。[对战桌](examples/HandCanvas/Duel.md#卡面视差和键盘对战) 修复悬停切键盘跳牌和丢失捕获后误出牌。严格 VM/native 各 10 项，原生鼠标与键盘回放双亡哈希同为 992300144。实体输入与独立高清角色原画待验。

- **日常画面验证只跑 HD**。保留窗口分辨率切换。HandCanvas 对战与收藏页使用数字键 1–4 请求 HD、FHD、QHD、4K。最新 HD 验收覆盖 1 键，其他按键的实机结果待验。
- **手牌视差与扫光**。[卡面和键盘对战](examples/HandCanvas/Duel.md#卡面视差和键盘对战) 已接入指针视差、分层粒子、抬牌与出牌扫光、右键特写。M4 HD 的鼠标与键盘轨迹双亡哈希同为 992300144，完整键盘胜局 VM/native 哈希 235580609。当前仍为八张牌共用四幅原画，独立高清角色分层与实体设备输入仍待验。

- **手牌与棋子交互**。[对战桌](examples/HandCanvas/Duel.md#抽牌让位与移动命中) 已按抽出距离合拢手牌，预览插入位，按 UID 保留棋子运动。M4 的 HD、4K 原生窗口在飞行 100 毫秒时复验移动命中、空位拒绝和跨侧松手，插入哈希均为 739064278。进程内 AppKit 注入，实体鼠标和触控仍待验。

- **依赖所有权候选**。可选 Input、Inventory、Camera2D、Tween 和 wang-json 的本地源候选已通过 13 个严格入口，真实配置领牌、短按、容量失败重试和缓动完成等组合测试 VM/native 各 6 项。VM 与原生 AOT 的领牌结果及三个屏幕坐标一致。只在临时清单中验证本地 path，详见[版本、迁移与命令](examples/optional-gameplay/Ownership.md)。
- **P0 正式锁仍阻塞**。五个 v0.1.0 提交未改，主入口仍有 11 条 E_BORROW_ESCAPE。待单独发布授权后按 JSON、四个库、消费端的顺序升级标签和锁。Find 系列及 JSON 子树改为独立快照，Tween 长期注册改为调用期监听。正式门槛是新标签能从空缓存解析、严格检查归零、组合回放和回调顺序一致。未验证 Windows 和 Linux。
- **P1 统一输入**。[键盘与手柄动作](examples/ChronoArena/ActionMapping.md) 复用公共 ActionMap，旧掩码保持兼容。M4 HD 下 AppKit 合成键盘和 GameController 离线快照在默认及交换绑定下各 214 tick 一致。修复快速三按和弹反停顿期间丢失后续连招。双窗口失焦与模拟断开重连经过 480 tick，哈希 28441775，零掉步。实体手柄、按键到画面延迟和持续 120 Hz 待验。
- **P1 技能时序与弹反**。[ChronoArena 技能时序](examples/ChronoArena/SkillTiming.md) 统一编辑持续伤害、每招一次刀光通知、取消区间和弹反时长。默认 J 三连、K 弹反追击。M4 HD 的 Agent CLI 七项编辑、五批拒绝、251 帧三条轨迹、AppKit 合成输入通过。修复了追击少一拍和冷却结束边沿。双目标时缓测试移动通知不改变战斗哈希。下一步扩展到可变长、多类型动画通知和多段持续区间。
- **P1 动作数据，双击与取消窗口通过**。[ChronoArena 双段斩](examples/ChronoArena/ComboTiming.md) 复用 GUID、Agent CLI 和公共 ActionTiming。M4 HD 下第 6、12 步分别命中，15–18 步可闪避取消，关闭后只能等动作结束。四批无效编辑均保留上次导入。历史[单次命中](examples/ChronoArena/StrikeTiming.md)、480 tick 哈希 28441775 和五个画面 CRC 保持不变。
- **P1 资源生命周期，CPU 样本通过**。可选 [SceneAssets](docs/scene-assets.md) 复用 WAL1，覆盖共享引用、别名、跨根隔离、失败逆序回收、重入与旧句柄失效。macOS arm64 VM/native 各 6 项。实际地图和背包资源切换时，VM 与原生 AOT 均读取 5 次、释放 5 次，共享 WAV 读 1 次。缺档后原场景仍持有 212,351 字节，重试并卸载后归零。
- **P1 资源生命周期，原生 GPU 样本通过**。[M4 HD 原生探针](docs/scene-gpu.md) 三轮真实绘制 Orbit 首图元、道具图集、内置字形与 CoreText 标题。阻塞与可选 [GL 同步对象队列](docs/scene-gpu.md#有界非阻塞退役) 均核对 4 个 VBO、9 张纹理、共享 HUD 与回退画面。16 个对象、3 批上限，另验 4 个对象饱和、同路径重入和尾部清理。正反顺序对照中释放阶段 P50 下降，整帧 P95 一降一升，保留阻塞默认。下一步验证实际战斗玩家、完整角色、窗口重建及长时运行。真实显存回收量和其他后端未测。

## 已落地（均有命令/数字证据）

- **wang 语言/工具链**：`4a8ac09` 硬重命名 415 条 PascalCase key（无别名，旧写法失败）；`90543f1` 重建内嵌 wasm 运行时 + wasm 虚拟 FS。解释器 `313/314`（1 skipped），native `239 passed/0 failed/14 unsupported`。自举：解析层固定点（`82ee3e8`，native 解析自身四个核心文件），真编译自举 `[blocked]`。
- **渲染**：GPU scene/depth/shadow PCF/tonemap/UI/camera stack/post volume/URP 编排；多 pass 引擎帧 `engine_frame`；软件视觉验收 `visual_verify`。Vulkan 深度已修通；真机 shader validator `[blocked]`（无 glslang/spirv-val）。
- **编辑器**：EditorUI/快捷键（ctrl+k、ctrl+shift+b 等）/inspector/hot reload/双实例 harness。
- **官方库**：`be_stdlib`（YAML 优先）、Spine 4.3 子集、Steam 离线模型、net_sync、fixed_tick 等。
- **物理**：定点 Q16/Q20 的 2D/3D 引擎、四叉/八叉/SAP broadphase、Frame/Performance Debugger、RenderDoc 探测（真捕获 `[blocked]`）。
- **分发**：exe/zip + SHA256SUMS；MSI 模板（WiX v7 需修 `-arch`，本机未通）；Android APK 已实出并验签；MuMu adb 管线已打通。
- **BlackEngine 主仓**：解释器 `629/629`，native `237 passed/0 failed/57 unsupported`（unsupported 为 AOT 未实现的 PascalCase builtin）。
- **Demo 仓库**：Demo2D（`f60e390` 吸血鬼幸存者 roguelike + Q 版赛璐璐，6/6 双端）、Demo3D（二次元 toon/描边，10/10 解释器中止）、NetSync/MiniGame-WX 待建。

## 硬约束（AGENTS.md）

- 物理定点、tick 唯一时间源；渲染 accumulator + alpha 插值，禁止可变 dt 进物理。
- 帧同步/状态同步/单机三态；稳定排序；Editor 无运行预览 + PNG/frame_hash 验收。
- 0 GC、无顶层 `var`、显式状态；禁止 C/C++ 依赖（AOT 纯 Rust）。
- 后端不支持显式拒绝；未跑过写“未验证”，缺能力写 `[blocked] 原因`。

## 硬阻塞 / 未验证

- 真编译器自举（子集无法解析自身全 Wang 源码）。
- 真机 shader / WebGPU / Metal / DLSS 5 / Steam 真接入 / 官方 Unity-chan/Spine 美术资源（许可或 SDK 缺失）。
- iOS app（Windows 无 Xcode）、MSI 成功编译（WiX `-arch` 不兼容）、RenderDoc 真捕获（DLL 缺失）。
- 网络 socket（Wang 无内置，wasm 排除）；跨进程双 editor 真联机仅模型。

## 下一步（优先级）

1. 微信小游戏平台：新仓库 `BlackEngine-demo-MiniGame-WX`，appId `wx5af590192c62a31a`，打包 + Vercel agent desktop 控制验证。
2. Nanite 参考实现：参考 https://github.com/VictorZakharov/threejs-nanites 做纯 Wang 可验证的虚拟几何子集（cluster LOD / 可见性），明确与 UE5 Nanite 的差距。
3. NetSync 3D FPS demo 仓库 + 双 editor 本机联机截图验收。
4. 完成残留车道（fixed_tick / physics_debug / editor dual instance 的网络中断恢复），登记接口并提交。
5. 用修复后的 wasm 运行时重打两个 demo APK，MuMu 点 Run 取渲染帧与 hash。
6. 持续补齐官方库面、URP 多相机/SRP 资产、平台纹理压缩与热更资产管线。

## 验证入口

```powershell
$w = "$env:USERPROFILE\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w test C:\Users\14170\Desktop\Code\neko233-Projects\BlackEngine -j 1
& $w test C:\Users\14170\Desktop\Code\neko233-Projects\BlackEngine -j 1 --native
```
## 2026-12-11 追加落地

- **Shell/CLI**：全仓切 pwsh 7（AGENTS.md），`tools/be-cli.ps1` 提供 Unity-CLI 风格命令与 `.be/commands/<name>.ps1` 项目级扩展；`be-cli doctor` 实测 pwsh=7.7.1 / wang / jdk27 / adb 全部可用。
- **可选官方模块**：`VirtualGeometry`（Nanite 思路子集）、`DynamicGI`、`SpriteLighting`（2D 精灵光照，显式顺序/光源、无历史包袱）；2D 游戏可不开这些模块。
- **网络**：`net_sync` 帧同步/状态同步/单机 + Loopback，`fixed_tick` accumulator/alpha，双 editor 实例 harness；`BlackEngine-demo-NetSync` 3D FPS demo（本机 server + 双 client）。
- **微信小游戏**：`BlackEngine-demo-MiniGame-WX`，appId `wx5af590192c62a31a`，纯 Wang 核心 + 确定性 WX 配置生成 + 控制面；真机 `[blocked]`。
- **打包验证矩阵**：BE zip ✅（28,009,551 B / SHA256 3C51C008…）、两 demo wasm bundle + Node host ✅（exit 0、hash 与 native 一致）、两 demo APK + MuMu install/launch/Run 截图 ✅、WX `[blocked]`、MSI `[blocked]`（WiX -arch）、iOS `[blocked]`。
- **AOT 兼容**：内置 key 无别名，但后端对 `Os.Args` 等 PascalCase key 补 lowering；`Math.Sin/Cos/Tan/Round/Sqrt` 仍显式 unsupported，pack 对此显式报告并降级 vm（不静默）。

## 最终全量验收（2026-12-12）

- BlackEngine 解释器：`wang test . -j 8` → **763 passed, 0 skipped, 0 failed, 763 total**（104 个测试文件）。
- BlackEngine native AOT：`wang test . -j 8 --native` → **371 passed, 0 failed, 0 unsupported→57 unsupported, 104 file(s)**；0 failed。unsupported 为 AOT 尚未实现的 PascalCase builtin/类型（如 `Math.Sqrt`、`ptr`、`byte[]`），均显式报错非静默降级。
- wang 编译器：解释器 `313 passed/1 skipped`，native `239 passed/0 failed/14 unsupported`。
- native 编译提速：`--fast-compile` 的 `opt_level=none` + verifier off 实测 codegen 176→143 ms，总构建 ~16% 提速，输出逐字节一致。

## Android 打包路线修正（2026-12-12）

- 当前 `tools/pack-apk.wang.ps1` 产出的是 WebView 承载 wasm bundle 的可安装 APK（BE 自有包名/标签、启动自动运行），已真机验证；但这**不是**用户期望的“Unity 式原生游戏 APK”。
- 目标路线：wang AOT 交叉编译 `aarch64-linux-android` 原生产物 + Android NDK 链接，BE 生成原生 Activity 壳直接加载 native library，不走 wasm/WebView。当前缺 NDK 交叉工具链 → `[blocked]`，待安装 Android NDK 后实做。
## 2026-12-19 · PostSettings 资产草稿
- `editor/src/PostSettings.wang`: `Checkpoint`/`DraftAvailable`/`RestoreDraft` 通过 `Recovery` 文本槽保存 `assets/post.json` 未保存修改，key `draft/asset/post.json`，baseline 绑定已保存文件 revision；`Open` 自动恢复，Workspace 900ms checkpoint 接入。
- `wang check src/main.wang` ok: 178 modules / 3582 functions / 318 structs。

## 2026-12-19 · 设备设置草稿
- `PadEditor`: 手柄/键盘映射新增 guarded draft（`draft/device/gamepad`、`draft/device/keyboard/<flat>`），基线绑定已保存 revision，`Open` 自动恢复，`Reload` 清理草稿，Workspace 900ms checkpoint 接入。
- 测试：`PadEditor.test.wang` 9/9、`PostSettings.test.wang` 8/8；`wang check src/main.wang` ok 178 modules / 3587 functions。

## 2026-12-19 基础底层继续推进（Mac mini / 最新 Wang）
- 官方库最新构建全量回归进行中：VM 27/27、native 27/27 通过（jobs=20），AOT 进行中。
- BlackEngine 2.4：`RecoveryStorage.wang` 与 `recovery_storage.ps1` 扩展到资产设置（`assets/post.json`）与手柄设置（`gamepad.settings.json`）真实磁盘草稿的 checkpoint/stale/recover 验证；`wang check tests/RecoveryStorage.wang` 通过（65 modules / 1652 functions / 145 structs），`PostSettings.test.wang` 8/8、`PadEditor.test.wang` 9/9。
## 2026-12-19 多线程逻辑车道基础
- 实现 `src/runtime/Threading.wang`：Game/Render/RHI 三逻辑线程，solo/paired/split 拓扑，StartFrame→SubmitRender→SubmitRhi→EndFrame 统一协议，WebGL 三车道共用单一物理线程且对调用方透明；有界跨车道队列。
- `tests/Threading.test.wang` VM 5/5、native 5/5；文档 `docs/threading.md`，`docs/architecture.md` 增加链接。当前是确定性单线程执行 + 车道契约，OS 线程绑定留给宿主后续接入。
- 2026-12-19: 新增编辑器 `ImportQueue` 模块（去重在途、同哈希跳过、有限重试、取消、显式缓存失效），测试 VM/native 4/4；Writer 未接入全窗口 UI 压力，2.5 仍未关闭。
- 2026-12-19: Threading 新增跨平台 `Profile`/`Detect`/`PlanTasks`/`SplitChunks`：桌面按 CPU×2 上限 192 预留交互线程，Android/iOS 预留主线程并 paired、worker 上限 6，WebGL/wasm 强制 solo 单块串行；VM/native 8/8。
- 2026-12-19: 编辑器新增 `AssetIndex`（增量差异、稳定分页/搜索、JSON 持久化、与 ImportQueue 联动），测试 VM/native 6/6；全窗口接入/压力仍待做。
- 2026-12-19: `AssetIndex.Upsert` 插入改为二分找位，`ImportQueue` 增加 path→index Map 定位；新增 `AssetIndexStress.test.wang` 3000 项压力（首扫入队/全部完成/二次扫描 0 重排/12 页稳定分页/搜索精确 total/100 更新+100 删除/JSON 持久化往返+队列失效），VM/native 1/1，耗时由 VM 2m13s 降到 29s（native 2.2s）。Workspace 全窗口 UI 接入仍未关闭。

## 2026-12-20 · blackengine-asset Manager 与智能分包

- 新增 `packages/asset-library/src/Manager.wang`：YooAsset 3.0.7 风格纯 Wang 管理器，四 PlayMode（EditorSimulate/OfflinePlay/HostPlay/WebPlay）、清单版本比较与 Pending 原子提交、bundle 依赖闭包与校验、资源加载/引用计数/递归 bundle 引用、标签下载器（并发上限/重试/大小与 SHA-256 校验/取消/进度）、缓存清理与坏包重下、RawFile 查询、事件日志。
- 新增 `packages/asset-library/src/SmartPack.wang`：确定性智能分包，依赖图校验、按 (Kind, Group) 聚合与超限拆分、FFD 打包、主包/独立包/子包/远程包预算、流式 `StreamOrder`、跨 bundle 依赖、微信 4/4/30MB 与抖音 4/4/20MB 默认配置、`PlanJson`。
- 测试：`Manager.test.wang` 5/5 VM+native，`SmartPack.test.wang` 4/4 VM+native，原 `Library.test.wang` 2/2 VM+native，目录合计 11/11 VM；文档 `docs/asset-manager.md` 与 README 入口已补。
- 下一步优先级与收益：P0 在导出器（mini-game/asset bundle tool）接线 SmartPack 与 Manager 状态机，让真实导出物读 `PlanJson` 并写微信 `subpackages`（收益最高，当前仅模型与测试通过）；P1 补 glTF/ASEprite 资源解析库；P2 微信开发者工具/真机热更断网验收。

## 2026-12-20 · 资产体系 P0–P2 收口

- P0 导出器接线：`minigame/asset-plan.mjs` 消费 `SmartPack.PlanJson`（`blackengine.assetplan/1`），校验 remote 双向一致与所有可移动资源覆盖；`minigame/package.mjs` 用计划分配覆盖默认 FFD；`tools/mini-game.ps1` 自动读取项目 `assets/asset-plan.json`（1 MiB 上限、拒绝链接）写入 `export.json.assetPlan`。
- P1 官方库：Wang 新增 `wang-gltf`（glTF 2.0 JSON/scene/node/mesh/material/animation/skin/camera/accessor/data URI/TRS world matrix；4/4 VM+native+AOT smoke）与 `wang-aseprite`（frames/layers/raw+zlib/linked cels/tags/palette/slices + RGBA8 合成；3/3 VM+native+AOT smoke），均为 `v0.1.0` 本地独立仓、`local_only:true`。
- P2 验收：新增 `minigame/tests/verify-hot-update.mjs` 与 `hot-update.test.mjs`。真实导出（显式计划把 atlas/atlasBytes/hd 放 remote）+ 本地 HTTP：首启注入 HD 503 后重试 1 次、缓存 atlas bin 与 HD PNG、正常绘制；断网重启 0 下载仍绘制成功；空缓存断网启动明确报 `Cannot download`。minigame 全量 Node 测试 83/83 通过。
- 未做/边界：未运行微信开发者工具真机（本机无微信 IDE/真机）；`tools/mini-game.ps1` 改动未在 PowerShell 下执行（macOS 无 pwsh）；wang-gltf 不解析 `.glb`/sparse，wang-aseprite 不支持 tilemap cel/自定义 blend。
- 下一步优先级与收益：P0 在 Windows 真机跑 `tools/mini-game.ps1` 接 `assets/asset-plan.json` 的导出回归（收益高，验证 PowerShell 接线）；P1 `wang-gltf` `.glb` + 外部 buffer host helper（收益中，覆盖主流 glTF 分发）；P1 `wang-aseprite` tilemap cel（收益中，覆盖 Tiled 工作流）；P2 小游戏远端资源版本清单/SHA-256 校验与 CDN 热更新（收益高，当前缓存不过期）。

## 2026-12-20 · 优先级 1–4 收口（Windows 真机回归 + GLB/tilemap + 远端清单热更）

- ① Windows 真机导出回归：`POKO-WINDOWS-DE` + pwsh 7.7.1，运行 `tools/mini-game.ps1 -Platform wechat` 消费显式 `assets/asset-plan.json`（`core_boot` main、`audio_pack` pkg1、`remote_atlas` remote）成功：15 文件、1,487,089 B（1.42 MB）、main 1,463,237 B、remote 1,061,327 B、`pkg1/` 子包、`remote/manifest.json`；`node minigame/package.mjs --inspect` exit 0，`game.js` 指向 `remote/assets/sprites.png`、`audio.1 -> pkg1/assets/1.wav`、`audio.2 -> assets/2.wav`，`game.json` 含 `pkg1/` 子包。
- Windows 回归修出的真实缺陷：`minigame/package.json`（`type=module`）与 `minigame/runtime/package.json`（`type=commonjs`）固定模块边界（父目录存在 `type=module` 时不再误判）；`settings.mjs::resolveProfile` 交叉校验其他平台配置段；`package.mjs::inspect` 不再向非微信平台传 `projectConfig`；`verify-package.mjs` 本地加载白名单补 `sha256.js`。新增 `douyin` 导出 inspect 回归与跨平台配置段回归测试。
- 测试：`node --test minigame/tests/*.test.mjs` 85/85 通过。官方 `tools/test-mini-game.ps1` 在当前沙箱仅 hardlink 用例受环境拦截（删除别名被移入回收站仍保留链接），跳过该环境受限用例的本地副本完整通过（EXIT=0，rejected=22）；导出、inspect、wechat/douyin 模拟宿主均通过。
- ② `wang-gltf` v0.2.0：新增 `.glb` 容器解析（12B 头、JSON/BIN chunk、4B 对齐、截断/坏 magic/坏版本拒绝）与 buffer 解析（data URI / GLB BIN / 外部 buffer、byteLength 校验）；测试 6/6 VM+native，AOT smoke PASS。
- ③ `wang-aseprite` v0.2.0：新增 tilemap cel 解析（tile ID + x/y/diagonal flip，zlib 瓦片数据，位运算用 `BitAnd` 实现）；合成显式跳过 tilemap cel；测试 4/4 VM+native，AOT smoke PASS。
- ④ 小游戏远端资源热更：`remote.manifest` 默认启用（`be.remote-manifest/1`，`version=sha256(...)`，逐文件 size+SHA-256 校验，纯 JS `runtime/sha256.js` 无 WebCrypto 依赖）；缓存过期/损坏带版本参数重下并二次校验，下载失败可软回退离线缓存并标记 `manifestOffline`；`--inspect` 强制校验清单；热更测试覆盖 503 重试→离线缓存→发布新 HD 热更→篡改拒载→空缓存离线失败。
- 下一步优先级与收益：P0 在真实微信开发者工具 / Android / iOS 真机跑小游戏导出与热更（收益最高，当前只到模拟宿主与真机导出物）；P1 将 `wang-gltf`/`wang-aseprite` 推到 `github.com/neko233-com` 并让 BlackEngine 导入器消费新能力（收益高，打通官方库到资产管线）；P1 用小游戏计划器自动生成 `asset-plan.json`（当前由项目手写，减少重复劳动）；P2 补 wang-gltf sparse 与 wang-aseprite 自定义 blend（收益中，格式覆盖更全）。

## 2026-12-20 · macOS 交叉开发/编译 Windows 工具（Kiri + MinGW + Wine）

- 新增 `tools/cross-windows.ps1`：自动发现 Kiri 与 Linux x86_64 Wang CLI，在 `blackengine-kiri-windows:local` 容器中用 MinGW 交叉编译任意 Wang 入口为 `x86_64-pc-windows-msvc` PE（`build/cross-windows/<entry>/blackengine.exe`），`-Run` 直接在 Wine 执行，`-NoBuild` 复用、`-FastCompile` 透传、`-AllowRunFailure` 供失败路径测试。
- 引擎主入口 `src/main.wang` 已实测 Mac 交叉编译 Windows PE（962,198 B / 0.92 MB），Wine 运行 `version` 输出 `blackengine 0.4.0-preview.1`；`scripts/kiri/windows-smoke.wang` Wine 输出 `kiri-wine-ok total = 45`。
- 新增 `tools/test-aseprite-windows.ps1`：把 `AsepriteImport.wang` 从 Mac 交叉编译为 Windows PE（813,194 B / 0.78 MB）并在 Wine 跑真实 fixture，输出 86 B PNG、SHA-256 `4ff93496…` 与 macOS native 完全一致；重复导入幂等，非法帧 9 返回非零且不改写 PNG。
- `src/tools/AsepriteImport.wang` 失败诊断补充 `doc.Error`（如 `bad_frame_size`），不再只报泛化错误；Mac `tools/test-aseprite-import.ps1` 回归 4 项拒绝通过。
- 文档：`docs/aseprite-import.md`、`docs/kiri.md` 增加 macOS/Linux 交叉编译 Windows 工具入口与实测记录。
- 下一步优先级与收益：P0 把 `tools/cross-windows.ps1` 接入 `scripts/verify-kiri.ps1`/CI 可选 stage 并覆盖 Windows 平台 PowerShell 回归（收益高，防跨平台回退）；P1 交叉编译更多导出类工具（模型/纹理打包）并 Wine 跑测试（收益中）；P1 Windows 真机同步仓库后用新 AOT 编译器重跑 `test-aseprite-import.ps1`（收益中）；P2 编辑器 `.aseprite` 自动发现/热转换（收益中，需 GUI 接入）。

## 2026-12-20 · 三平台交叉工具链收口（Windows/Linux PE+ELF）

- 新增 `tools/cross-linux.ps1`：基于 Kiri `blackengine-kiri-linux:local`（镜像补 `gcc libc6-dev`），支持任意 Wang 入口编译 `x86_64-unknown-linux-gnu` ELF、`-Run`/`-WorkingDir`/`-RunArgs`、`-NoBuild`、`-FastCompile`、`-AllowRunFailure`。
- 新增 `tools/test-cross-linux.ps1` 和扩充 `tools/test-cross-windows.ps1`：两端全套回归覆盖 smoke、main version、AsepriteImport（86 B PNG、SHA-256 `4ff93496…`、非法帧拒绝且不改写）、AtlasBuild（64×64 三输出哈希与三平台一致）、TexturePack（KTX 152 B、SHA-256 `e2ba2882…`）。Linux 实测：smoke 22,032 B、main 283,256 B、Aseprite 128,544 B、Atlas 210,144 B、Texture 161,016 B；Windows 实测：731,225 / 962,198 / 813,194 / 885,498 / 826,745 B。
- `scripts/verify-kiri.ps1` 自动发现 `kiri`/`docker` 并接入：`-Scope Windows` 运行 `tools/test-cross-windows.ps1`，`-Scope Linux` 运行 Linux agent stage 与 `tools/test-cross-linux.ps1`；Mac mini 实测两 scope 均 `status=passed`（`build/ci/kiri-windows-verify.json`、`build/ci/kiri-linux-verify.json`）。`AGENTS.md`、`docs/kiri.md` 已更新三宿主构建规则。
- 下一步优先级与收益：P0 编辑器 `.aseprite` 自动发现/热转换（收益高，资产管线从 CLI 延伸进编辑器日常流）；P1 `wang-gltf` 接入资产导入/导出工具链（收益高，覆盖 3D 模型）；P1 双平台交叉编译 `AudioDeviceProbe`/`MixProbe` 等原生探针或 `BuildPlan` 工具（收益中）；P2 Windows 真机同步新编译器后跑全量 PowerShell 回归（收益中，确认真机与 Kiri/Wine 一致）。

## 2026-12-20 · 官方 wang-gltf 接入资产工具链

- 将官方 `neko233-com/wang-gltf` v0.3.0（tag `9fb5739`）vendoring 到 `packages/wang-gltf`（保留 README/测试），根测试新增 `tests/GltfOfficialPackage.test.wang` 8/8 VM+native 通过；官方包测试 VM 8/8、native 8/8。
- 新增 `src/tools/GltfInspect.wang`：识别 `.gltf`/`.glb`，解析外部 `.bin`/data URI/GLB BIN 缓冲，输出确定性 `blackengine.gltf-inspect/1` 摘要（scene/node/mesh/primitive/vertex/triangle/material/texture/animation/skin/camera/accessor/buffer 计数）；坏 glTF 明确 `Invalid glTF` 非零退出。
- 新增 `tools/gltf-fixtures.ps1` 生成外部 `.bin` glTF 与嵌 BIN `.glb` fixture（3 顶点/1 三角形/2 accessors/1 buffer）及坏文件；接入 `tools/test-cross-windows.ps1` 与 `tools/test-cross-linux.ps1`，两端均验证 glTF/GLB 成功与坏文件拒绝。实测产物：Windows PE 810,196 B（0.77 MB）、Linux ELF 143,200 B（0.14 MB）、macOS Mach-O arm64 272,232 B（0.26 MB）三端摘要一致。
- 下一步优先级与收益：P0 编辑器 `.aseprite` 自动发现/热转换（收益高，资产日常流）；P1 将 `GltfInspect` 接入 `be`/资产 CLI 与 `.meta` 导入管线（收益中高，把摘要/校验前置到导入）；P1 双平台交叉编译更多原生探针/构建工具（收益中）；P2 Windows 真机全量回归（收益中）。
- `be asset gltf PROJECT ASSET` 接入（`tools/gltf-asset.ps1`）：校验 assets/ 下 `.gltf/.glb`、拒绝链接/`..`/`~` 结尾/超 64 MiB，自动构建并缓存 `GltfInspect` native AOT，成功补齐 `.meta` 并输出 `blackengine.gltf/1` JSON，失败不写 `.meta`。`tools/test-gltf-asset.ps1` 实测 3 资产/3 GUID、重复检查稳定、6 项拒绝通过；文档 `docs/gltf-import.md`、README 已补。
- 下一步优先级与收益：P0 编辑器 `.aseprite` 自动发现/热转换（收益高）；P1 把 `GltfInspect` 摘要接入 `read-scene`/场景导入预算校验（收益中高，提前拦截超预算模型）；P1 双平台交叉编译更多原生探针/构建工具（收益中）；P2 Windows 真机全量 PowerShell 回归（收益中）。
- `read-scene.ps1 -InspectGltf` 接入场景预算校验（默认总 2M 顶点 / 4M 三角形，可调参数），`cook-scene.ps1` 透传；`test-gltf-asset.ps1` 9 项拒绝通过（含顶点/三角形超预算与坏 GLB），`assets/models.scene.json` 烘焙通过。
- 下一步优先级与收益：P0 编辑器 `.aseprite` 自动发现/热转换（收益高，需 GUI 接入）；P1 把 `GltfInspect` 摘要写入导入报告/资产审计（收益中）；P1 双平台交叉编译更多原生探针/构建工具（收益中）；P2 Windows 真机全量 PowerShell 回归（收益中）。
- 交叉 suite 追加 `CheckConfig.wang`（cwd `items.json` 单行表、`Crypto.Sha256`、ConfigReload 行数）：Windows PE 758,960 B（0.72 MB）、Linux ELF 94,120 B（0.09 MB）均输出 `schema=blackengine.table/1 rows=1 sha256=985db5c8…`，与宿主 PowerShell 文件 SHA-256 一致；`tools/checkconfig-fixtures.ps1` 共享 fixture。
- 下一步优先级与收益：P0 编辑器 `.aseprite` 自动发现/热转换（收益高，需 Windows GUI 验收）；P1 把 `GltfInspect`/CheckConfig 摘要写入导入报告/资产审计（收益中）；P1 双平台交叉更多工具（收益中）；P2 Windows 真机全量 PowerShell 回归（收益中）。
- 安全加固：`GltfInspect` 拒绝外部 buffer URI 绝对路径/盘符/`..`/反斜杠分段/空段（`Invalid glTF buffer uri`），WiX 无关；坏 URI fixture 已入交叉 suite 和 `test-gltf-asset.ps1`（10 项拒绝）；三条平台输出保持一致（Windows 811,639 B / Linux 143,784 B）。
- 下一步优先级与收益：P0 编辑器 `.aseprite` 自动发现/热转换（收益高，需 Windows GUI 验收）；P1 将 glTF 外部 buffer 链接/大小检查纳入 `be asset gltf`（收益中，封堵链接绕过）；P1 双平台交叉更多工具（收益中）；P2 Windows 真机全量 PowerShell 回归（收益中）。
- 外部 buffer 校验：`GltfInspect` 增加 `externalBuffers` 计数；`be asset gltf` 校验外部 buffer 位于 `assets/`、普通文件无链接、路径/段合法、单文件与合计 ≤64 MiB，GLB 带外部 buffer 拒绝；交叉 suite 断言 gltf externalBuffers=1 / glb=0（Windows 812,183 B、Linux 143,824 B）。另修正上一行 PLAN 的笔误：无 WiX 相关事项。
- 编辑器 `.aseprite`：`Importer.Scan` 收录 `.png`/`.aseprite` 并忽略 `~` 段；`Select` 将 `.aseprite` 第 0 帧热转为缓存 PNG（`build/editor-aseprite/<sha256>.png`），`Inspector` 显示 `ASEPRITE`；`editor/tests/AsepritePreview.test.wang` VM 通过（86 B，SHA-256 与导入器一致）；`wang check editor/src/main.wang` 183 模块通过。
- 下一步优先级与收益：P0 Windows GUI 验收编辑器 `.aseprite` 选择/预览/保存并加入 GUI 回归 fixture（收益高，封住唯一未实测面）；P1 官方库更多接入（protobuf v3 / crypto / mongodb 驱动按游戏用频排序，收益中高）；P2 Windows 真机全量 PowerShell 回归（收益中）；P2 macOS/Linux 宿主直接跑 `editor` CLI 辅助验证（收益中）。
- 官方库批量接入：vendoring `wang-lz4`/`wang-protobuf`/`wang-crypto`/`wang-mongo`/`wang-tiled`/`wang-obj` v0.1.0（保留上游测试）；新增 `tests/OfficialLibraries.test.wang` 6/6 VM+native；各包上游测试 5/5、5/5、6/6、2/2、2/2、4/4 VM+native。新增 `src/tools/Lz4Codec.wang`（`blackengine.lz4/1`，坏块拒绝不写输出）与 `tools/test-lz4-tool.ps1`、`tools/lz4-fixtures.ps1`；交叉 suite 新增 LZ4 压缩/解压/坏块拒绝（macOS 210,056 B / Linux 79,152 B / Windows 745,187 B，三端 74 B 压缩哈希与 124 B 解压哈希一致）；`verify-kiri` 增加官方库与 LZ4 静态检查。
- 下一步优先级与收益：P0 将 LZ4 真正接入 `.assetbundle` 或小游戏资源压缩路径（收益高，否则官方库只停在离线 CLI）；P0 Windows 真机 GUI 验收编辑器 `.aseprite`；P1 用 `wang-protobuf`/`wang-crypto` 落一套示例网络协议或存档加密工具（收益中高）；P1 `wang-tiled`/`wang-obj` 接入资产导入/场景 CLI（收益中）；P2 `wang-mongo` 真机/容器集成测试（收益中，需 MongoDB 服务）；P2 跑最新完整 `verify-kiri.ps1 -Scope Windows/Linux` 写入报告。
- 资产 CLI 扩展：新增 `src/tools/ObjInspect.wang`、`src/tools/TiledInspect.wang` 与 `tools/text-asset.ps1`（`be asset obj` / `be asset tiled`）消费官方 `wang-obj`/`wang-tiled`，输出 `blackengine.obj/1`/`blackengine.tiled/1` 并补齐 `.meta` GUID；`tools/test-text-asset.ps1` 通过（OBJ 4 顶点/2 三角形/AABB，Tiled 4 格/3 使用格/2 对象，2 资产/2 GUID，11 项拒绝，坏输入不写 `.meta`）。
- 下一步优先级与收益：P0 将 OBJ/Tiled inspect 加入 Windows/Linux 交叉 suite（收益中高，跨平台 C ABI/IO 验证）；P0 Windows 真机 GUI 验收编辑器 `.aseprite`（收益高）；P1 LZ4 真正接入 `.assetbundle`/小游戏压缩路径（收益高，受格式与 JS 运行时约束）；P1 用 `wang-protobuf`/`wang-crypto` 落示例网络/存档工具（收益中高）；P2 `wang-mongo` 容器集成测试；P2 最新 `verify-kiri.ps1 -Scope Windows/Linux` 报告。
- 存档编解码：新增 `src/tools/SaveCodec.wang` + `tools/test-save-codec.ps1`（LZ4 + AES-256-CBC + HMAC-SHA256，HKDF 子密钥，64 B key hex）；实测 640 B → 149 B，3 项拒绝；修复 `wang-crypto RandomHex` UUID 连字符 bug 并推送上游 `c252e2b`。OBJ/Tiled 已接入 Windows/Linux 交叉 suite（Linux obj 78,760 B / tiled 84,616 B；Windows obj 744,166 B / tiled 747,370 B，坏输入拒绝）。
- 下一步优先级与收益：P0 Windows 真机 GUI 验收编辑器 `.aseprite`（收益高）；P1 将 SaveCodec 加入 Windows/Linux 交叉 suite 或引擎存档示例（收益中高）；P1 `.assetbundle` 引入 LZ4 需浏览器纯 JS 编解码器或保持 gzip 流式（收益高但改动大）；P2 `wang-mongo` 容器集成测试（收益中）；P2 最新完整 `verify-kiri.ps1 -Scope Windows/Linux` 报告（收益中）。
- Kiri 全量回归（最新 `96c69de` 之上）：`scripts/verify-kiri.ps1 -Scope All -DockerContext kiri -WangExe .../wang-linux-x64` 通过，`status=passed checks=39 failed=0 blocked=0`；Linux/Windows 交叉 suite 均覆盖 LZ4、OBJ、Tiled、SaveCodec（Linux saveCodec 103,424 B / Windows 772,737 B，密文均 149 B，错误密钥拒绝）。
- 下一轮建议：P0 Windows 真机 GUI 验收编辑器 `.aseprite`（收益高，覆盖真实桌面窗口/选择/预览）；P1 `.assetbundle` LZ4 化需浏览器纯 JS LZ4 编解码或保留 gzip 流式（收益高但改动大）；P1 `wang-mongo` 容器集成/真实服务回归（收益中）；P1 为 `wang-protobuf`/`wang-crypto` 增加引擎网络协议/存档接入示例（收益中高）；P2 `wang-tiled` TMX/CSV 解析、`wang-obj` MTL 材质（收益中）。
- 原生本机增量安全编译（2026-12-20）：新增 `scripts/build-cache.ps1`（由 `scripts/guard.ps1` 加载）提供 `Invoke-BeBuildBin`，跨平台内容寻址缓存：编译器哈希 + 宿主/架构 + 参数 + 环境 + `wang.toml`/`wang.lock` + `wang package-graph` 本地模块哈希；命中前重算产物 SHA-256/字节数，私有 stage 编译后原子发布，按 key 文件锁互斥，48 项/1 GiB LRU 清理，无历史备份。依赖索引快路径跳过重复 package-graph（key 计算 167ms → 78–87ms；主入口命中 185ms → 98–102ms；主入口冷编译 1.79s → 命中 0.10s，约 17x；fixture 冷 1.21s → 命中 0.07s）。新增 `scripts/test-build-cache.ps1`：同 mtime 源码改动失效、参数失效、缓存字节损坏自动重编恢复、Force/NoCache、LRU 清理全部通过。已接入 `scripts/build.ps1`、`be build`（`-Force`/`-NoCache`/`-Output`）、LZ4/SaveCodec/OBJ/Tiled/Aseprite/glTF 工具。`AGENTS.md` 改为三平台各宿主当前目录原生编译，不做 Kiri、不做历史备份；旧 Kiri/cross 脚本仅保留可选；新增 `docs/native-build.md`。
- 下一步优先级与收益：P0 把剩余直接调用 `build-bin` 的脚本（`scripts/pack.ps1`、`scripts/bench.ps1`、`tools/be-cli.ps1`、编辑器/探针脚本）统一迁到 `Invoke-BeBuildBin`（收益高，减少重复 1–5s 冷编）；P0 在 Windows/Linux 宿主原生实跑 `test-build-cache.ps1` 与主构建（收益高，验证三平台路径/文件锁/Unix 位）；P1 `scripts/test.ps1` 研究复用 Wang native test 产物缓存（收益高但依赖编译器能力）；P2 缓存根按平台/项目隔离可选参数（收益中）。

## 2026-12-20 · 增量构建缓存迁移、资产库扩展、alpha 纹理/网格简化、编辑器资源索引接线

- **CI 统一 BuildWorld 口径（`a346093`）**：`docs/ci-cd.md`、`docs/verification-audit.md`、`AGENTS.md`、`ci/test-ci.ps1` 统一为“CI 统一走 BuildWorld；BuildWorld 已实际跑通即验证 Jenkins 支持/兼容能力；后续不再反复验证，只保留必要运行验证入口”。`ci/test-ci.ps1` 断言 221 passed / 0 failed（含 8 个 `*.pipeline.ts` 存在性校验）。另一车道 `15c561a` 已带 build-cache TSV 索引优化与 `scripts/test-build-cache.ps1` Linux 隔离修复。
- **P0 build-cache 迁移**：上游同轮 `31c4676` 让 `Invoke-BeBuildBin` 自动识别任意 `build-bin` 输出名、恢复 `-SlotWaitSeconds` 透传并迁移 6 个工具脚本；本提交 `74c1c54` 再迁移 75 个 host ps1（scripts 7、tools 9、editor 59：49 tests + 8 verify + native-editor/verify-ui-headless），`editor/tools/test-editor-contract.ps1` 的构建调用随 `aacd520` 迁移。保留 `tools/demo-player/build.ps1` 直调（其 `build-bin --mode app` 产出 MSVC 链接用 `game.obj`，与可执行缓存契约不符）。Linux 实测：`scripts/test-build-cache.ps1` PASS（miss 6228ms / hit 116ms）；`tools/test-scene-matrix.ps1 -Count 1024` PASS（560ms）；`tools/test-asset-library.ps1` PASS（VM 11/11、native 11/11、readback `png=196947 audio_frames=7680`）；diagnose 包二次命中 `cached=True compileMs=0`；全仓 452 个 ps1 AST 解析 0 bad。未迁移脚本 `tools/cross-linux.ps1`、`tools/cross-windows.ps1`、`scripts/verify-kiri.ps1` 未动。
- **P1 官方资产库扩展**：`wang-obj` 新增 `MtlMaterial`、`ParseMtl`（newmtl/Ka/Kd/Ks/Ns/d/illum）、`Model.MtlReferences`、`MaterialCount`，`ObjInspect` 追加 `materials`；`wang-tiled` 新增 TMX XML 子集（csv 与内联 `<tile gid/>`、objectgroup 基础对象）、JSON CSV data、`Map.RenderOrder`，`TiledInspect` 追加 `renderOrder`。测试：wang-obj 6/6、wang-tiled 4/4（均 VM+native）；根 `tests/OfficialLibraries.test.wang` 8/8 VM+native；AOT smoke OBJ `2 / 012023 / 1.0`、TMX `2 / 7 / p / 3.5`；`tools/test-text-asset.ps1` `ok:true, objTriangles:2, tiledUsed:3, rejections:11`。边界：MTL 不解码贴图/bump/反射/mtllib；TMX 不解析 tileset/terrain/base64 deflate-zlib/无限分块/polygon 等；XML 无 DTD/实体展开。
- **BC7 alpha 纹理烹饪 + 网格简化**：`src/core/TextureBc7.wang` 新增 `PackRgba`/`Bc7EncodeBlockRgba`/`Bc7DecodeBlockRgba`（mode 6 独立 alpha），修正 p-bit 端点乘 2 偏差；`src/assets/TexturePack.wang` BC7 支持非不透明输入并生成预乘 alpha 加权 mip（全透明块保持 0），ASTC/ETC2 仍显式拒绝 `non_opaque_alpha`。`tests/TextureBc7.test.wang` 8/8、`tests/TexturePack.test.wang` 7/7 VM+native；AOT smoke `tex_ok=true bytes=112`。新增 `src/assets/MeshSimplify.wang`（确定性顶点聚类简化、目标三角形预算、去退化、顶点压缩、平均位置/法线/UV），`tests/MeshSimplify.test.wang` 3/3 VM+native，AOT smoke `mesh_ok=true tri=1`。文档 `docs/texture-compression.md`、`docs/texture-pack.md`、`docs/render-lod.md`、`openspec/changes/streaming-assets-and-player-targets/tasks.md` 2.4 进展记录已更新（设备侧预算校准属外部）。
- **P0 编辑器 AssetIndex/ImportQueue 接线**：新增 `editor/src/LibraryIndex.wang`（Stage/Load/Feed/Summary/Pending，SHA-256 指纹，`Editor/asset-index.json` 持久化；Linux 用 `host.WriteText`，Windows 分支走 `Sys.FsWriteTextAtomic`）；`Production --inspect library` 追加 `index` 摘要；`Workspace` 在 Project 工具可见时把浏览行送入索引并更新状态栏 `Assets indexed N`；修复 `Host.CreateExclusive` Linux 误用 macOS open flags。`editor/tests/LibraryIndex.test.wang` 3/3 VM+native；Linux 持久化实测 `persisted:true entries:3 revision:3`、重启加载 `loaded_entries=3 rev=3`；`wang check editor/src/main.wang` ok（186 modules / 3898 funcs / 345 structs）。
- **最终回归**：`scripts/test.ps1 -Jobs 4` all gates green（interpreter 1210 passed / 0 skipped / 0 failed；native 1210 passed / 0 failed / 0 unsupported，174 files）；`ci/test-ci.ps1` 221/0；`scripts/test-agent.ps1` 13/0；日志 `build/ci/final2-*.out`。
- **仅外部真机/环境项**：Windows 整窗编辑器 contract/UI 长时压力及 `Sys.FsSetRoot` 原子写分支；Windows HWND/WGL/D3D12、macOS arm64 Cocoa/NSOpenGL 真 GPU；Kiri Linux stage 需可写 cgroup2；BuildWorld 生产实例/多 Worker；iOS Xcode archive、Android keystore；设备侧网格/纹理质量预算与玩家资源包实机上传校准；`tools/demo-player` MSVC 对象链接路径独立于缓存迁移。

## 2026-12-20 · P2 增量缓存收口

- `Invoke-BeBuildBin` 新增 `-ArtifactName` 支持非可执行产物缓存；`tools/demo-player/build.ps1` 改为固定 stage + 项目内 `.be-build-cache` 缓存 `game.obj`；`scripts/verify_runtime.ps1` 过期提示改为 `scripts/build.ps1`。当前全仓仅 `scripts/build-cache.ps1` 与 Kiri/cross 容器兼容脚本保留 `build-bin` 文本，宿主脚本全部走缓存。
- 回归：`scripts/test-build-cache.ps1` 新增 `--mode app` 对象产物 miss→hit 断言，Linux/macOS 均通过（mac hit 51ms，Linux hit 117ms）；Mac `test-audio-monitor` / `test-asset-audit` 通过；Linux 两项亦通过（audit 16 rejections）。
- Kiri/Windows 交叉验证（Docker/Kiri + MinGW + Wine，非原生 Windows 宿主）：临时下载 Linux x86_64 `wang` 到 `build/wang-linux-x64` 后，`tools/test-cross-windows.ps1 -Kiri /opt/homebrew/bin/kiri -WangLinux build/wang-linux-x64` 全绿（`ok:true`，main 0.4.0-preview.1、Aseprite/atlas/texture/glTF/CheckConfig/LZ4/OBJ/Tiled/SaveCodec 全部通过，EXIT 0）。该路径验证 Windows PE 编译与 Wine 运行行为，不覆盖原生 Windows PowerShell/路径/文件锁/ACL。
- P2 缓存隔离：`Invoke-BeBuildBin` 新增 `-CacheScope <scope>`（或 `BE_BUILD_CACHE_SCOPE`），在共享 `-CacheRoot` 下按平台/项目追加隔离目录，合法字符 `[A-Za-z0-9._-]`；非法 scope 拒绝，不同 scope 不复用条目。`scripts/test-build-cache.ps1` 新增 scope miss→hit→跨 scope miss 与非法 scope 断言，Mac 实测通过（firstMs 1575 / hitMs 53 / scopeIsolated true）；`docs/native-build.md` 已记录。P2 增量缓存项全部落地。
- 下一步计划（按收益排序）：
  1. **P0 自动生成 `asset-plan.json`**：从资产索引/依赖图直接产出 SmartPack 计划，消除手写计划漂移；导出器与校验共用同一份。
  2. **P0 Manager 接入小游戏运行时**：`Manager.wang` 目前是纯 Wang 状态机模型/测试；把同一清单、依赖闭包、引用计数、标签下载与四 PlayMode 接进 `minigame/runtime`，让智能分包和边玩边下真正跑在导出物里。
  3. **P1 导入器消费官方库新能力**：glTF/ASEprite 导入器接 `.glb`/tilemap/材质摘要，减少与 `GltfInspect`/Aseprite 工具链的口径分叉。
  4. **P1 增量缓存补完**：原生 Windows PowerShell 实跑（当前执行通道缺 PowerShell）；`wang test --native` 产物缓存需上游编译器支持输出目录/缓存开关。
  5. **P2 真机验收**：微信开发者工具/Android/iOS 热更断网验收；`wang-gltf` sparse 与 `wang-aseprite` 自定义 blend。
- 未关闭外部项：Windows 原生宿主实跑（当前 Windows 环境无 PowerShell 执行通道）；`wang test --native` 缓存需上游编译器支持；Kiri/cross 容器脚本保留为可选兼容。
## 2026-12-21 · 纹理补全、拖尾丝带、TextAnimation 扩展、动态 TTF/i18n、依赖图 JSON

- **纹理压缩**：BC7 解码全 mode 0–7（`TextureBc7Tables.wang` 独立纯 Wang 表），编码补全 mode 0–4/7 逐模式入口（`Bc7EncodeMode0Rgb/1Rgb/2Rgb/3Rgb/4Rgba/7Rgba`，`tests/TextureBc7Encoders.test.wang` 2/2，六模式与外部 `bc7_cli` 解码逐像素一致，新增全模式 `Bc7EncodeBlockOptimalRgba` 选优），mode 5/6 与 `Bc7EncodeBlockBestRgba` 选优保留；ETC2 新增 EAC alpha 块与 RGBA8 ETC2_EAC 块编解码（`Etc2DecodeAlphaBlock/EncodeAlphaBlock/DecodeBlockRgba/EncodeBlockRgba/SizeRgba`）与扩展 T/H/planar 编码（`Etc2EncodeTBlock/EncodeHBlock/EncodePlanarBlock` 纳入 `Etc2EncodeBlock` 误差选优，修正 H 模式 bit3 权重），`tests/TextureEtc2.test.wang` 11/11 detex oracle 一致；ASTC 编码扩为单分区单平面 RGBA 多权重网格（4×4/4×3/3×4/4×2/2×4/3×3/2×3/3×2，`AstcEncodeBlockGridRgba`/`AstcEncodeGridSupported`，9 配置按误差选优，`tests/TextureAstc.test.wang` 27/27，astcenc 5.0 解码 16 像素逐字节一致）；`TexturePack` 支持 BC7/ASTC/ETC2 alpha 预乘加权 mip（ETC2 非不透明写 `0x9278`，不透明 `0x9274`），`tests/TexturePack.test.wang` 9/9。以上均 VM + native；未实现：BC7 率失真/联合迭代、ETC2 punch-through 编码、ASTC 多 partition/dual-plane/HDR/大权重网格编码、真机 GPU 校验。文档 `docs/texture-compression.md` 及接口节已更新。
- **拖尾丝带**：新增 `src/game/TrailRibbon.wang`（有向挤出、斜接限位、渐细渐隐、弧长 UV、固定容量复用、图像裁剪），旧 `Trail.wang` 不变；`tests/TrailRibbon.test.wang` 9/9、`Trail.test.wang` 7/7 VM+native；PNG `build/shots/trail-ribbon.png` 96×64 18,564 B 非黑 1016 像素，SHA-256 `b973798724975ea17add04175896754f274b141e8b54476568aad098d4225d2a`；文档 `docs/trail-ribbon.md`。
- **TextAnimation**：新标签 `[fadeout]`、`[scale]`、`[slide]`、`[jitter]`、`[rainbow]`、`[uppercase]`、`[lowercase]`；字形 `age`、`Component.revealProgress/milestones/words`、`Effect.active/progress`、`GlyphMilestone/WordMilestone/CompleteMilestone/NextMilestone/MilestonesAtOrBefore`；`Component.test.wang` 7/7、`Extended.test.wang` 9/9 VM+native。
- **原生动态 TTF/OTF 与热加载**：新增 `src/ui/DynamicFont.wang`（`glyf` 与 CFF1 Type 2 轮廓、cmap 4/12、复合字形与 CID FDSelect、8 子行抗锯齿 alpha、glyph+size 缓存、换行排版/绘制、GPOS `kern` PairPos 1/2 + Extension 9 字距与 pair 缓存、GSUB `liga`/`rlig` 连字 type 4 / Extension 7 与 `DynamicFontBitmapGid/AdvanceGidPx/MatchLigature/IsCff`，不依赖静态图集）与 `src/ui/FontHotLoader.wang`（区域字体栈、逐字跨字体回退、revision 严格递增与 checksum 校验、失败保留旧字体、同字体相邻连字与字距）；`tests/DynamicFont.test.wang` 9/9 VM+native（真实 Noto Sans/Serif SC TTF、STIX General OTF CFF、i18n FontBook、布局/像素/Store 字距与连字验证）；文档 `docs/dynamic-font.md`。旧 5×7 `Text.wang` 与 BEF1 `FontAtlas.wang` 保持。
- **i18n 包**：新增可选纯 Wang 包 `packages/i18n`（`blackengine-i18n 0.1.0`，目录/占位符/复数/事务热更/覆盖/字体描述符与区域栈），11/11 VM+native，临时消费者路径依赖经 `wang package-graph --json`、`wang check`、`wang run` 验证；`README.md` 记录 API 与边界。
- **依赖图 JSON**：Wang 原生 `wang package-graph PATH --json [--portable] [--declarations]`；新增 `tools/package-graph.ps1`（严格校验无重复键/格式/唯一 ID/entry/import 目标/OutFile）与 `be deps` 入口，`tools/test-package-graph.ps1` 25 断言通过；文档 `docs/package-graph.md`。
- **动态字体宿主接线**：`src/Player.wang`（`Surface` 持有 `FontStore`/`locale`/`textLayers`，新增 `PlayerOpenSized/PlayerLoadFont/PlayerBindLocale/PlayerSetLocale/PlayerAddText/PlayerClearText/PlayerDrawText`，`PlayerDraw` 追加文本层）与 `src/editor/Editor.wang`（`EditorState` 同套字段与 `EditorLoadFont/EditorBindLocale/EditorSetLocale/EditorAddText/EditorDrawTextLayers`，`EditorRender` 面板后叠加）；`tests/FontHostWiring.test.wang` 2/2 native 通过（VM 见最终回归），默认无文本层输出不变；`docs/dynamic-font.md` 与接口节更新。
- **OpenSpec/契约**：新增变更 `openspec/changes/texture-text-trail-i18n-completion`，追加 `docs/interface-lock.md` 2026-12-21 节与 `docs/unity-parity.md` 行状态。GPOS `kern` 字距、GSUB `liga`/`rlig` 连字与 CFF1 OTF 轮廓已实现（`tests/DynamicFont.test.wang` 9/9 VM+native）；未验证项：真机 GPU/移动端/编辑器宿主接线、CFF2/`seac`/GSUB 上下文/mark/RTL/可变/彩色字形、上述未实现纹理模式。

## 2026-12-20 · 第二批增量开发（Quat / asmdef CLI / UI 字形缓存 / OBJ MTL 解析）

- **四元数核心（`b02767f`）**：`src/core/Bmath.wang` 补齐 `QuatIdentity/FromAxisAngle/FromEuler/Mul/Conj/Len/Dot/Norm/Inverse/RotateVec/ToMat4`、`Mat4ToQuat`、`QuatSlerp`（Z-Y-X 与 `Mat4Trs` 对齐、近零/零轴安全、最短弧 slerp 夹取 t∈[0,1]）；新增 `tests/QuatMath.test.wang` 12 用例 VM+native 全过；`docs/interface-lock.md` §4.1、`docs/lane-notes/core.md` 已同步。
- **`.asmdef` CLI（`9d030ac`）**：新增纯 Wang `src/tools/AsmdefCli.wang`、`tools/asmdef.ps1`（`Invoke-BeBuildBin` 缓存原生工具）与 `be asmdef validate|prune`，只读扫描目录输出 `blackengine.asmdef/1`；`tests/AsmdefCli.test.wang` 4/4 VM+native，`tests/Asmdef.test.wang` 15/15 VM+native，端到端 `tools/test-asmdef.ps1` `ok:true modules:4 rejections:10`；`docs/asmdef.md`、`docs/unity-parity.md` 已更新。
- **OBJ MTL inspector（`fa3cd9d`）**：`src/tools/ObjInspect.wang` 读取同目录 `mtllib` 指定的 `.mtl`（拒绝目录/穿越/绝对路径/非法名字），输出 `mtlFiles/missingMtlFiles/undefinedMaterials/mtlMaterials/materialData`；`tools/text-asset.ps1` 输出深度修正为 10；`tools/test-text-asset.ps1` `ok:true objTriangles:2 tiledUsed:3 rejections:12`（4 资产/4 GUID，含缺失 MTL、未定义材质、非法 mtllib 拒绝）。
- **UI 字形缓存（`eed27d1`）**：`src/ui/Batch.wang` 新增实例级 glyph sprite 缓存（按字形/字体/尺寸/着色策略 key，保存 5×7 墨点偏移，跨控件命中免掩码解码），保持既有 frame_hash/批次统计兼容；`tests/UiGlyphCache.test.wang` 6/6 VM+native，UI batch/text/CanvasSystem 回归全绿；基准 1000/5000 项文字列表 5000 项约降 10–15%，1000 项因 ms 量化噪声区间重叠；软件后端逐像素写帧缓冲与真 GPU 文字 mesh 合批仍属后续/真机项，`docs/bench.md`/`docs/ui.md` 已记录。
- **wang 并行车道收口**：`../wang` 工作树已验证并分阶段提交推送至 `81892da`（SIMD float32 Min/Max `1b6dec1`、memview bounds traps `5b4dc27`、CLI refs/bench/schema-diff `81892da`，含并行车道文档改动）；工作树已清空该批改动。后续新出现的并行改动不属本批。
- **最终回归**：`scripts/test.ps1 -Jobs 4` all gates green（interpreter 1232 passed / 0 skipped / 0 failed；native 1232 passed / 0 unsupported，177 files）；`tools/test-text-asset.ps1`、`tools/test-asmdef.ps1`、`ci/test-ci.ps1` 221/0、`scripts/test-agent.ps1` 13/0 全过；日志 `build/ci/final4-*.out`。
- **下一步优先级（可落地）**：P0 `asset-plan.json` 自动生成与校验共用；P0 小游戏 `Manager.wang` 接入 runtime 导出物；P1 导入器统一消费 glTF/ASEprite 新能力；P1 `scripts/test.ps1` native 产物缓存（需上游）；P1 进一步 UI 字形渲染缓存覆盖缩放/alpha 与真 GPU 合批（需真机）。
- **仅外部项**：Windows 原生 PowerShell/GUI 整窗、HWND/WGL/D3D12；macOS arm64 Cocoa/NSOpenGL；Kiri cgroup2/BuildWorld 生产；iOS/Android 工具链；真机资源包/设备预算校准。

## 2026-12-20 · 第三批增量开发（AOT PNG / Gesture / Prefab YAML asset / Editor YAML / SRP 真处理器 / BVH / Package 落盘）

- **ImageIo AOT PNG（`1576b60`）**：`SavePng` 用平衡递归 `JoinRange` 去 `List.Join`；`tests/ImageIo.test.wang` 2/2 VM+native；AOT PNG 落盘样本 656 B / 72 B / 268 B；`docs/ui-validation.md` blocker 改 implemented。
- **wang 并行车道（`d3847bb`、`404340e`、`4731b50`）**：递归 generic class 拒绝、能力门禁 backstop、确定性 replay 摘要、analysis/profiler 归因与多包契约测试已测试并推送；工作树后续新改动继续按同口径核对收编。
- **UI Gesture（`0d439ec`）**：纯 Wang 确定性手势状态机（tap/long-press/drag/pinch/rotate，调用方注入时间/坐标，惯性复用 ScrollView）；`tests/Gesture.test.wang` 15/15 VM+native；未接 CanvasSystem 输入管线仍标未验证。
- **Prefab YAML asset（`f227a70`）**：`Doc.assets` + `SceneIoYaml` 非空 `asset:` 转义行 + `PrefabFromDoc` 驱动实例化/换资源；`tests/Prefab.test.wang` 13/13、`SceneYaml` 4/4、`EditorIo` 5/5 VM+native；`docs/prefab.md` done。
- **PhysicsCore 四元数插值（`8a83544`）**：`QuatFixedNormalize` + 最短弧 `QuatFixedNlerp`；`Interpolate` 不再产生非单位中点或反向端点对消；`tests/PhysicsCore.test.wang` 16/16 VM+native。
- **Editor YAML 存读（`5091e4b`）**：`EditorSave/EditorLoad/EditorLoadText` 支持 `.yaml/.yml` 与内容自动分派，行格式默认不变；`tests/EditorYaml.test.wang` 5/5 VM+native；`docs/scene-format.md` done。
- **SRP 真处理器（`5b0da4d`）**：live `copy` 真读源文件并落盘；`compress` 用 `wang-lz4` 真压缩封 `BE-LZ4-1` 头；`strip` 改诚实 blocked，去除 ×9/10 假算；`Srp` 11/11 + `SrpLive` 6/6 VM+native；`docs/srp-build-pipeline.md` 更新。
- **SpatialIndex BVH（`26d8d3f`）**：确定性 BVH 后端接入 Broadphase/Snapshot；`tests/SpatialIndex.test.wang` 15/15 VM+native；1000 对象 2D comparisons=31527 vs brute 499500；`docs/spatial-index.md` done。
- **PackageManager 落盘（`3dcc56d`）**：缓存纯 Wang 复制到 `Assets/Plugins/<name>`（跳过 `.git`、预算/链接/名非法拒绝、staging+rename 原子替换）；`PackageManager` 8/8、`PackageInstall` 8/8、`PackageClone` 4/4 VM+native；`Cli.wang` 接入并修 `ArgValue`；`docs/package-manager.md` 更新。
- **并行车道 `00b24d7`**：SmartPack plan 自动生成、小游戏 runtime Manager JS 桥与 importer 摘要已合入远端并纳入本轮全量回归。
- **最终回归**：`scripts/test.ps1 -Jobs 4` all gates green（interpreter **1277 passed / 0 skipped / 0 failed**；native **1277 passed / 0 failed / 0 unsupported**，182 files）；`ci/test-ci.ps1` **221/0**；`scripts/test-agent.ps1` **13/0**；日志 `build/ci/final6-*.out`。
- **未验证/外部项**：Windows/macOS 原生宿主/GUI 整窗、真机 GPU、Kiri cgroup2、iOS/Android 工具链；SRP strip/签名/平台 SDK 仍 blocked/planned；Gesture 接主输入管线待整合；`../wang` 工作树若再有新并行改动继续审计后提交推送。

## 2026-12-20 · 第四批增量（小游戏 AB 包 / native 缓存 / Android headless）

- **P0/P1 收口**：`asset-plan.json` 自动生成、`Manager` JS 运行时接入、glTF 材质摘要 + ASEprite tilemap 摘要、`scripts/test.ps1` native 缓存探测均已在 Windows 实跑并通过；本轮补上上游 `wang test --native --native-cache-dir`（源码/依赖/编译器/过滤/profile 哈希缓存 test exe，Linux 实测 miss 4.00s → hit 0.10s，改动源文件 3.69s 重新编译）。
- **P2 微信 AssetBundle**：新增 `BEAB`/`be.assetbundle/1` 容器（`minigame/asset-bundle.mjs` + `minigame/runtime/asset-bundle.js`），`remote.bundle:true` 按 SmartPack remote bundle 产出 `remote/bundles/*.assetbundle`，manifest 记录 bundle 元数据；运行时整包校验缓存 + 成员级 SHA-256 解包 + 离线缓存恢复；`inspect` 复验归档；minigame 全量 98/98。
- **P2 Android Headless**：新增 `tools/android/verify-headless.ps1`（一次性 AVD、无窗口、TCG 回退、可选文件推入 SHA-256 校验、`finally` 强制停止并删除全部 AVD/缓存）；本机实测 `android-30;aosp_atd;x86_64` 在无 KVM 下 TCG 启动并完成 `adb shell`（约数分钟）。
- **仍需真实外部环境**：微信开发者工具真机/云真机断网热更、iOS 真机、实体 Android 设备与 CDN 回源压测；Windows 原生宿主实跑仍只由脚本探测/历史运行覆盖，不在本 Linux 环回。

## 2026-12-20 · 第四批增量开发（PNG/WAV/AssetBundle/BC1 alpha/VirtualCamera/Component/Perf 火焰图）

- **PerfDebugger 帧级火焰图（`616eb05`）**：`FlameFolded(p,which)` 输出标准折叠栈（ops/bytes/allocs/calls，仅 self>0，无帧返回空串）；`FlameGraph(p,width,maxRows)` 输出有界 ASCII 火焰条（width 1–80、maxRows≥1、双跑逐字节一致）；`tests/PerfDebugger.test.wang` 9/9 VM+native；CPU/GPU 采样计时栈仍 planned。
- **纯 Wang AssetBundle（`17a62bb`）**：`src/assets/AssetBundle.wang` 实现 `AbEncode/AbParse/AbHas/AbRead`（`be.assetbundle/1` BEAB 容器），与 `minigame/asset-bundle.mjs` 固定向量 372 字节逐字节一致；严格校验魔法/版本/头长/ASCII JSON 语法/路径安全/排序连续 offset/无未引用字节/汇总 hash/逐条 SHA-256，坏输入 `ok=false` 不 panic；`tests/AssetBundle.test.wang` 6/6 VM+native；Wang 产物经 JS `openAssetBundle(...).verify()` 通过。
- **BC1 透明编码/烹饪（`329f95b`）**：`TextureBc` 新增 `PackRgba/EncodeBc1BlockRgba(Threshold)/DecodeBc1BlockRgba`，混合/全透明块走三色调色板 + 索引 3 透明槽（修复 RGBA 分量提取 bug）；`TexturePack` 新增 `bc1` 烹饪（8 B/block、GL 0x83F1、alpha mip 链）；`tests/TextureBc.test.wang` 13/13 + `tests/TexturePack.test.wang` 10/10 VM+native；运行时 RGBA 采样/软件双线性仍 planned。
- **VirtualCamera 扩展（`a30f609`）**：确定性 Noise（value noise，seed/幅度/频率三轴）、ClearShot 可中断平滑混合、StateDrivenCamera 状态键→vcam+fallback、Timeline 时间戳 keyframe（稳定排序/clamp/可重算）；`tests/VirtualCamera.test.wang` 16/16 VM+native；Mario 接线/正交主渲染/编辑器面板仍 planned。
- **WAV PCM 解码（`f0f8e5d`）**：新增 `src/audio/Wav.wang`（`WavDecode/WavDecodeFile/WavLoadClip`），支持 RIFF/WAVE PCM fmt 1 的 8/16/24/32-bit、单/双声道 → Q15，显式错误码不 panic、上限 16,777,216 采样；`tests/AudioWav.test.wang` 11/11 VM+native；mp3/ogg/FLAC/ADPCM、真实声卡仍 planned。
- **Component archetype/强类型 getter（`6381dee`）**：`RegSignature/RegSignatures/RegArchetypeCount/RegArchetypeEntities` 确定性签名查询；`CameraCompFov/SetFov/Priority/SetPriority/Follow/SetFollow/Pos` 强类型持有侧访问器；`tests/Component.test.wang` 7/7 VM+native；SoA 批量迭代优化仍不做。
- **PNG 解码（`782a3d5`、`2ee797d`）**：`ImageIo.LoadPng`（优先 `png_compressed.decode_rgba8`，预算/错误码显式）+ 纯 Wang `PngDecode` 回退（8-bit 非隔行 type 0/2/3/4/6、CRC32、zlib inflate、5 种滤波、PLTE、预算）与 `LoadPngImage`（转 RGB Image，alpha 直通丢弃）；`tests/PngLoad.test.wang` 14/14 VM+native；16-bit/隔行/tRNS 仍不支持，GPU/原生玩家接线仍 planned。
- **文档对账（`c9416ee`、`870c6ab`、`646d8e8`）**：Core 编辑器 Hierarchy 嵌套/Console 搜索/框选多选、`Trail`、Perf 火焰图、Prefab 嵌套+override、Animator bone 轨道按代码/测试实录更新，未实现的变体资产/面板、蒙皮、采样栈保持 planned/partial。
- **最终回归**：`scripts/test.ps1 -Jobs 4` all gates green（interpreter **1330 passed / 0 skipped / 0 failed**；native **1330 passed / 0 failed / 0 unsupported**，185 files）；`ci/test-ci.ps1` **221/0**；`scripts/test-agent.ps1` **13/0**；`node --test minigame/tests/*.test.mjs` **98/98**；日志 `build/ci/final8-full.out`。
- **未验证/外部项**：Windows/macOS 原生宿主与 GUI 整窗、真机 GPU、Kiri 可写 cgroup2、iOS/Android 工具链、微信开发者工具真机、CDN 生产；`../wang` 并行车道仍有活跃未提交改动，待稳定后单独收编。

## 2026-12-23 · 第五批增量（vbuilder 默认技能自动拉取 / 五库候选所有权复核 / 原生跨宿主对账）

- **BlackEngine 默认 skill `vbuilder` 自动拉取（本地链路完成，待真实远端推送端到端）**：
  - 新增源 skill `skills/vbuilder/SKILL.md` 与仓库默认 `.opencode/skills/vbuilder/SKILL.md`（SHA-256 一致，已写 `opencode.json` `permission.skill.vbuilder=allow`）。语言口径锁定为 **vbuilder-pipe**（自有维护规范，`.vbuilder` 后缀、显式 `|>`，借鉴业内优秀 pipe 设计；竞品只参考 `Bndrwe/bob` 的工作流与自检闭环，不用 Sculta-Pipe / `.pipe` / Bob-Pipe 规范），强调可调试（阶段 trace、阶段截断）与可验证（`check`、`verify`、确定性 `mesh_hash`）。
  - 新增 `tools/ensure-vbuilder.ps1`（默认拉取到 BlackEngine 兄弟目录 `../vbuilder`，远端默认 `https://github.com/neko233-com/vbuilder.git`；clone/fetch/干净 main `ff-only` → `wang get` → `Invoke-BeBuildBin` native `--no-plugins` 增量构建 → `vbuilder spec` 冒烟 → 单行 JSON `blackengine.vbuilder-ensure/1`）与 `tools/default-skills.ps1`（在线 `Materialize` 先拉后写 skill；`-Offline` 纯本地物化）。
  - `tools/be.ps1` 新增 `be skill list|ensure|materialize` 与 `be vbuilder ensure|<args>`；Core/Full 桌面发行输入清单、Windows release 清单同步纳入；模板 `PROJECT-AGENTS.md` / `PROJECT-DESKTOP-AGENTS.md` 已补使用说明（`templates.ps1 Create` 仍保持零外部进程契约）。
  - 测试：`tools/test-vbuilder-skill.ps1` 16/16 断言通过（含本地 git fixture clone→缓存命中→远端推送增量 pull 重建→脏工作区/分支保护→4 类拒绝路径→离线/在线物化→发行清单断言）；`test-desktop-distribution.ps1`、`test-windows-release.ps1`、平台模块测试通过。OpenSpec `vbuilder-default-skill` 已建，真机 GitHub 端到端拉取与 GUI 实跑待 vbuilder 首个公开提交推送后复验。
- **vbuilder 独立公开仓（兄弟目录，纯 Wang，CLI + GUI）**：独立目录 `/Users/solarisneko/Desktop/Code/Wang-Projects/vbuilder`（非 submodule/worktree），公开主仓 `https://github.com/neko233-com/vbuilder`（用户给定镜像 `https://github.com/luodoctor/vbuilder` 待同步）。截至本节记录，几何内核（Primitives/Ops/Csg）、软件 Gouraud 渲染、GLB/OBJ/STL/PLY 格式、wang-gui 原生界面骨架与 `Diagnostics.wang`（`vbuilder.report/1` JSON、行列号/hint、部件水密/体积/包围盒检查）已写入，`Script.wang`（vbuilder-pipe 解析器）与正式 `main.wang` CLI 正在并行车道收尾，尚未产生首个 commit/push。
- **五个可选库 + wang-json 候选所有权复核（严格候选全绿，正式锁未动）**：新增可复用脚本 `tools/verify-optional-candidates.ps1`（在隔离 lease 复制兄弟仓未提交候选源码与独立 `WANG_HOME`，不改兄弟仓和原 `wang.lock`）。Wang Release `889b1159` 实测：组合 13 项 `--ownership` 全过（原正式锁的 11 条逃逸在候选中清零）、五个库 14 个独立测试文件 `--ownership` 全部 0 错误（旧表 36–72 条库内诊断不再复现）、14 个测试文件 VM+native 全过、主程序 AOT 与 VM 输出逐字一致（`reward=collected cards=2 ...`）。五仓均含 MIT LICENSE/README/测试。正式升锁仍需单独发布授权后按 JSON → 四库 → 消费端发布新 tag，不可覆盖 `v0.1.0`。详见 `examples/optional-gameplay/Ownership.md`。
- **原生宿主跨宿主对账**：
  - **Linux x86_64（Ubuntu 22.04，原生主机直跑）**：AgentCli `--ownership` 63 模块通过；`agent-prefab-compose` 的 EditorTools Prefab 5 项用例 VM 5/5、native AOT 5/5 通过。
  - **修复编译器选路测试 fixture（原 `main` 已坏）**：`scripts/test-wang-resolver.ps1` 的隔离引擎树漏拷 `resolve-gui.ps1`、`bootstrap/apps.ps1` 等文件，且手写 `runtime.json` 仍是旧两字段格式，与现行 `be.desktop/1` 清单及 Full 安装包需 bundled `module-pack` 的契约不符。补齐 fixture 文件与最小合法 `be.desktop/1` 锁后，macOS arm64（`host=macos-arm64`）与 Linux x86_64（`host=linux-x64`）双双通过（`resolver=ok`，编译器实跑 0 次）。
  - **插件跨宿主 Linux 项推进后仍 `[blocked]`**：原 `编译器版本过旧`（缺 `zlib.DecodePrefix`）已通过在该 Linux 宿主隔离干净目录（`/home/user/Projects/linux-cross-verify/wang`，提交 `7d7f4a0`）原生 `cargo build --release` 重建 Wang Release（SHA-256 `9af99fc7564739b88e9a71241ace6e18511a14a99541cbc7fdaf2f8be53e1ad4`，耗时 7 min 18 s，未触碰用户旧 checkout）解决。用新编译器跑 `tools/test-plugin-downloader.ps1`：`wang-fetch` 编译通过且单包 HTTP `inspect`/`fetch` 用例通过，但在 `batch lock.json --into Libs --jobs 2` 失败于退出码 **139（SIGSEGV）**；诊断副本改 `--jobs 1` 同样 139，说明是 `wang-fetch batch` 在 Linux native AOT 下的崩溃而非多线程竞态（上游 `wang/tools/wang-fetch` native 运行时问题）。测试官方参数未改动，条目保持未勾选；证据日志在 Linux `/home/user/Projects/linux-cross-verify/plugin-new-compiler2.log`。
  - **Windows 原生宿主 `[blocked]`**：目标机现有 checkout 停在旧分支 `master`（未改动），pwsh 7.6.11 不满足仓 ≥7.7 门槛，无 MSVC `cl.exe`/`link.exe` 或 MinGW 链接器，`wang` 无 release 二进制且无法在本机原生构建。因此 `agent-prefab-compose` 与插件双平台条目保留未勾选。
- **真实 GitHub 端到端拉取与 vbuilder 公开仓（已闭合拉取链路）**：`https://github.com/neko233-com/vbuilder` 公开仓已推送首个 commit `3d07557` 及修复 commit `6528e8d`、`a191227`、`dad422b`；`https://github.com/luodoctor/vbuilder` 亦已 public 并同步镜像（Linux `gh` token HTTPS git push 被 GitHub 拒绝，已改用 `gh api` Git Data REST API 编写幂等镜像脚本 `/home/user/Projects/vbuilder-mirror-sync.sh` 同步）。新增 `tools/test-vbuilder-github-e2e.ps1` 对真实 GitHub `neko233-com/vbuilder@dad422b` 实测 **9/9 步骤全过**：在线 Materialize 新克隆+native 构建+`spec` 冒烟 5.91 s（dirty=false）→ skill 字节一致 → 二次 Ensure 缓存命中 3.36 s → `eval`/`verify` `mesh_hash` 跨次一致（`444133483`）→ `trace --json --until-stage 1 --dump-dir` 输出阶段数组并落 OBJ → 失败 `check` 非零退出结构化 JSON → GLB 导出与 `inspect` 回读 → `mcp` stdio JSON-RPC 冒烟。原始证据 `build/vbuilder-github-e2e-result.json`。vbuilder 内部复合几何示例边界由 vbuilder 独立仓测试持续覆盖。
- **GUI 原生窗口实测与未验证边界**：vbuilder 独立 GUI 二进制（`src/gui.wang` → `build/bin/vbuilder-gui`）已从**公开提交 `dad422b` 干净克隆**独立 native 构建并在 Mac mini（Apple M4 OpenGL）实窗截图通过：`./build/gui/vbuilder examples/quad_plate.vbuilder --capture cap/shot.bmp --json` 退出码 0、`{"ok":true,"capture":"cap/shot.bmp","parts":12}`，1280×840 画面含左侧部件树/预设/相机按钮、中央光照 3D 板件模型、底部导出与状态栏，非全黑（证据 `build/shots/vbuilder-gui-quad_plate.png`）。注：早期 `a191227` 的 `GuiApp.wang` 曾误传 `ensure_parent(capture_path + "/_marker")` 把截图文件建成目录，已在 `dad422b` 修复。其余边界：BlackEngine 本仓改动尚未 commit/push（按项目规则需明确推送授权）；外部五库新标签未发布（需单独发布授权）；OpenSpec CLI 本机未安装，`openspec validate` 未跑。

## 2026-12-23 · 第六批增量（vbuilder 与默认拉取链路跨平台三宿主实测）

- **vbuilder 公开主仓跨平台提交（已推送 `neko233-com/vbuilder` `main`）**：
  - `68cfb19`：`src/FsUtil.wang` 统一 `\`→`/` 分隔符、Windows `cwd` 大小写不敏感前缀剥离与根尾斜杠处理、`ext_lower` 仅在最后一个 `/` 后匹配扩展名（带点目录不再误判）；`src/main.wang` `gui` 支持 `VB_GUI_EXE` 环境变量与 `build/bin/vbuilder-gui[.exe]` 自动查找、传绝对路径给子进程；`scripts/build.ps1` 新增 `-Target` 交叉编译（输出到 `build/<target>/bin/`，交叉目标自动跳过宿主 smoke/test），并处理非 Windows 全新克隆 `wang get .` 不补 typed Git 缓存的问题（隔离目录解析锁内 tag、严格核对 commit 与 `wang.lock` 一致后再重试，不改锁）；新增 `tests/platform_paths.test.wang` 与 `docs/platforms.md`。`src/Csg.wang` 中 Organizer 子车道的未完成改动未纳入提交。
  - `e5e480d`：修复 Wang Win64 freestanding PE 下 `Io.ReadLine` 为编译期空桩导致 MCP 直接 EOF 退出的问题——`src/Mcp.wang` 在 Windows 用 Win32 `ReadFile(GetStdHandle(-10))` + 64 KiB 复用缓冲读取 stdin。同步将跨平台实测结果写入 `docs/platforms.md`。
- **三平台确定性一致（原生 AOT 真机执行）**：`mug` `mesh_hash=258830456`（体积 `85256.783447`）、`quad_plate` `mesh_hash=106367482`（体积 `48000.0`）在 macOS arm64（Apple M4）、Linux x86_64（Ubuntu 22.04）与 Windows x86_64（POKO-WINDOWS-DE）完全一致。
- **三平台 GUI 与 MCP 实测**：
  - Windows：交叉编译出的 Win64 `vbuilder.exe` / `vbuilder-gui.exe` 在 POKO-WINDOWS-DE 直接运行，`vbuilder gui` 自动找到 `build/bin/vbuilder-gui.exe`、在桌面 RTX 5060 OpenGL 开窗截图（1264×801 客户区，非全黑，PNG 存于 `build/shots/vbuilder-gui-win-x64.png`）并 exit 0（约 1.1 s）；反斜杠+带点目录导出/inspect/trace `--dump-dir` 全过；MCP 在 LF/CRLF/文件重定向/PowerShell 管道下均返回 2 条合法 JSON-RPC。
  - macOS：本机 native GUI 与 `vbuilder gui` 自动查找截图通过（Apple M4 OpenGL），`platform_paths` 等 7 个相关 native 测试文件 43 项全过。
  - Linux：CLI native AOT 4.7 s 构建并通过 `verify`/GLB/PNG 导出/MCP；GUI 23 模块 native 编译通过，运行期因 Wang Linux 纯静态 AOT `dlopen` X11/GLX 触发段错误（上游静态链接问题，已记录于 vbuilder `docs/platforms.md` §4），改用 `wang run src/gui.wang` 在 Xvfb + llvmpipe 下实窗跑通并截图非全黑（`build/shots/vbuilder-gui-linux-xvfb.png`）。
- **BlackEngine 拉取与 skill 同步**：`tools/test-vbuilder-github-e2e.ps1` 对公开 `main`（`e5e480d`）实测 9/9 步骤通过（在线克隆+构建+冒烟 5.59 s，二次缓存命中 3.23 s），结果写入 `build/vbuilder-github-e2e-result.json`；`skills/vbuilder/SKILL.md` 增补跨平台构建/GUI/MCP 说明并同步 `.opencode/skills/vbuilder/SKILL.md`（SHA-256 `4567f1b6…` 一致），`test-vbuilder-skill.ps1` 16/16 通过。详细矩阵见 `docs/vbuilder-skill.md` 与 vbuilder 仓 `docs/platforms.md`。
- **Linux 侧 BlackEngine 自动拉取复验**：在 Linux 隔离 BlackEngine 根（pwsh 7.7.1）运行 `ensure-vbuilder.ps1 -Action Ensure`：首次在线克隆公开 `main`（`e5e480d`）到兄弟 `../vbuilder`、native AOT 构建与 `spec` 冒烟通过（27.8 s、dirty=false）；二次 Ensure `action=current`、`buildCached=true`；`default-skills.ps1 -Action Materialize` 在线物化通过且写入工程的 `SKILL.md` 字节一致；`platform_paths.test.wang` Linux native 3/3。`luodoctor/vbuilder` 镜像已同步至 `e5e480d`（两仓 tree SHA 均为 `71a19dd3…`，镜像 commit `f0d000f`）。跨平台测试临时分支、临时目录均已清理。

### 2026-12-23 · 交叉编译崩溃与失败专项修复（vbuilder `829f337` + Wang 链接器补丁）
- **根因 1（Linux `-Target linux` 交叉报 `stdio.h file not found`）**：Wang 交叉 C 编译默认调宿主 `cc --target=x86_64-unknown-linux-musl`，macOS 无 musl sysroot。修复：`vbuilder/scripts/build.ps1` 在未设 `TARGET_CC` 时自动在 `build/.cross-cc/` 生成 `zig cc` 包装器（zig 自带 musl/glibc sysroot，自动把 Rust 四段三元组转 zig `arch-os-abi` 格式；缺 zig 时明确提示安装，不再抛 C 头文件谜语）。
- **根因 2（Linux GUI native AOT SIGSEGV）**：Wang 对 glibc Linux AOT 强制 `-static`，静态 glibc 进程内 `wang-gui` `dlopen` X11/GLX 引入第二套动态 glibc 状态。修复（Wang 链接器补丁，存档于 vbuilder 仓 `patches/wang-linux-dlopen-dynamic.patch`，Wang `main` 本机工作树已应用未 push）：glibc Linux 目标 `.o` 引用 `wang_ptr_resolve`/`wang_ffi_resolve` 或启用插件宿主时动态链接 libc，纯 CLI 与 musl 目标继续 `-static`。
- **实测证据（非仅编译通过，全部目标机实跑）**：
  - macOS→Win64 `f490302` 交叉（1 s）在 Windows RTX 5060 真机跑：SHA 与构建机一致，`spec` exit 0，`mug=258830456`、`hex_nut=2090284890` 跨平台一致、`bracket` b=0 vol `18802.453947`，GUI 自动拉起 exit 0（0.5 s），MCP 2 条 JSON-RPC / 6 tools。Windows 临时目录已清。
  - macOS→Linux `x86_64-unknown-linux-gnu` 自动 zig 交叉（CLI+GUI 1 s，无需环境变量）：Linux VM 直跑 `mug`/`hex_nut` 哈希一致，GUI native ELF 在 Xvfb llvmpipe **直跑** exit 0。
  - macOS→Linux `linux`（musl 静态 CLI）自动 zig 交叉（3 s）：静态 ELF 在原版 Ubuntu 22.04 直跑 `spec` exit 0、`mug=258830456`、`hex_nut=2090284890`。
  - Linux 本机用打过最终补丁的 Wang Release（SHA `c6f43fa6…`）原生 `build-bin` GUI：直跑 exit 0，`examples` native 4/4、`platform_paths` 3/3 通过；Mac Wang Release SHA `ace03f5b…`（单测 `linux_link_flags_default_static_unless_dlopen` 双端通过）。
- **回归与同步**：BlackEngine `test-vbuilder-github-e2e.ps1` 对 `829f337` 曾 **9/9 通过**、`test-vbuilder-skill.ps1` **16/16 通过**；`luodoctor/vbuilder` 镜像同步至当时 tree。后续上游与深度闭环见下一节。

### 2026-12-23 · 交叉编译与全链路深度验证最终闭环（Wang `bd2822e5` + vbuilder `710e912`，均已 push）

- **Wang 链接器修复合入上游**：`neko233-com/wang` `main` 已推送 `bd2822e563576c0e7651a6b6fd37db0f5dfbbdc3`（glibc 非 musl 目标在插件宿主或 `.o` 含 `wang_ptr_resolve`/`wang_ffi_resolve` 时省略 `-static`，musl 恒静态；含单测、`docs/` 与 OpenSpec `linux-dlopen-dynamic`）。同一根因导致的 `wang-fetch batch` Linux native SIGSEGV（`inet_pton`/`fmemopen`/`libcurl` dlopen）随之消除：Linux VM 上 `test-plugin-downloader.ps1` 未改参数返回 `ok:true`（batch 去重、并发峰值 2、缓存 0 新增请求、消费工程 VM+native 均通过）。
- **`flange` 交叉超时根因与修复**：并非交叉编译器本身坏，而是中途把 canonical 顶点/面排序放进 `repair_mesh`，改变了 4 次串联 `cut` 的中间网格顺序 → 第 4 次 `build_tree` 早期切平面选到掠射面导致单次多边形插入组合细分爆炸（Linux 原生新源码同样复现超时，交叉 gnu 与 musl 现象一致）。最终修复改为 `src/Csg.wang` 完全不动、只在 `Diagnostics.mesh_hash` 内对 **1e-4 量化顶点位置多重集 + 绕序保持循环旋转后的角点 9 元组**做稳定归并排序规范化哈希。修复后 `flange` 在 Linux 交叉 gnu（8.4 s）、交叉 musl（10.8 s）、Linux 原生（8.5 s）、Win64 交叉（5.6 s）全部 `rc=0` 无超时。
- **目标机真实直跑矩阵（vbuilder `710e9127eea26c23d7f30850ab2e9692e9237e9f`）**：
  - Windows 真机（POKO-WINDOWS-DE，主桌面 RTX 5060）：Mac 交叉 PE32+ CLI 6 示例 `verify` 全部 `ok=true`（`mug=321782107`、`quad_plate=1641224250`、`hex_nut=139328182`、`bracket=505606639`、`flange=1066192801`、`gear_mount=1660686843`），MCP `initialize`/`tools/list` 返回 2 条 JSON-RPC exit 0，GUI native AOT `--capture` exit 0（1264×801，像素均值 `0.157807`）。测试目录已清理。
  - Linux 真机（Ubuntu 22.04）：交叉 gnu 与交叉 musl-x64 CLI 6 示例全部 `rc=0` 无超时，哈希与 Win64 交叉 **6/6 逐位一致**；交叉 gnu GUI native AOT 在 `xvfb-run` 直跑 `--capture` exit 0（cwd 内相对路径，`parts` 非零，1280×840，像素均值 `0.160892`）。
  - 跨编译器/CPU 架构哈希口径：`mug`/`quad_plate`/`hex_nut`/`gear_mount` 4 个示例在 Win64 交叉、Linux gnu/musl 交叉、Mac arm64 native、Linux x86_64 native 全部逐位一致；`bracket`/`flange` 跨不同编译器/架构因 1e-4 量化边界舍入差 `mesh_hash` 不同（Mac native 分别为 `1707528876`/`173298894`，Linux native 为 `1607360320`/`1505260139`），但 `tris`/`volume`/`boundary_edges=0` 全平台一致，已如实写入 `docs/platforms.md`。
  - `mesh_hash` 基元黄金常量更新为 `prim.box(2,3,4) = 20898613`（VM 与 native 一致），Mac native 12 个测试文件全量通过、ownership `ok`。
  - 护栏：`scripts/build.ps1` 对 musl 目标（`linux`/`linux-arm64`/`*musl*`）加 `-WithGui` 直接报错提示改用 `x86_64-unknown-linux-gnu`（静态 musl 无法 `dlopen libX11`）。
- **镜像与 BlackEngine 回归**：`luodoctor/vbuilder` 镜像 commit `9656bb1b`（`Mirror from neko233-com/vbuilder@710e9127`）与主仓 tree SHA 均为 `8ee63f846c00b15d6fef507001971cdb244ae447`。BlackEngine `test-vbuilder-github-e2e.ps1` 对 `710e912` 实测 **9/9 通过**（在线克隆+构建+冒烟 5.01 s、二次缓存 2.85 s、示例哈希 `2032579618` 跨次一致），`test-vbuilder-skill.ps1` 16/16、`scripts/test-wang-resolver.ps1`、`test-desktop-distribution.ps1`、`test-windows-release.ps1`、`test-platform-modules.ps1`（12）、`test-templates.ps1`（15）全过；两份 skill SHA-256 `7d1e9a0ec8037f2592b553e9192bcf7eb1725a0074007381aa870192d5e684ce`。
- **如实保留的 `[blocked]` / 未安装项**：`linux-arm64` 交叉产物为合法静态 AArch64 ELF，但无 arm64 Linux 机器且 VM 未装 qemu-aarch64，真机运行 `[blocked]`；Windows 本机原生编译仍因缺 MSVC/MinGW 与 release `wang.exe` `[blocked]`（Win64 交叉产物已真机跑通）；本机未安装 `openspec` CLI，`openspec validate` 未执行（任务勾选均依据对应脚本实测结果）。
