## 1. 手牌优先
- [x] [狐与枫叶](../../../examples/HandCanvas/README.md#狐与枫叶) 的耳后遮挡、鼻尖停留与吹起、胡须和循环在 M4 HD 对照通过，重叠手牌键鼠交接、拖动期间重置与存档顺序校验均有定向回归。
- [x] [金龙特写](../../../examples/HandCanvas/README.md#金龙特写) 在 M4 HD 回读瞳孔跟随、龙须摆动、锦鲤遮挡和分叉吐息。主体局部独立绘制，底画沿用原图。
- [x] [键鼠接续](../../../examples/HandCanvas/Duel.md#卡面视差和键盘对战) 验证悬停第 4 张后左右选牌与预览，捕获中断或重复按下不会结算。HD 窗口使用进程内事件。
- [x] [卡框内视差、分层粒子与扫光](../../../examples/HandCanvas/Duel.md#卡面视差和键盘对战) 在 M4 原生 HD 验证图层、数值保护、六秒循环和棋子隔离。特写左右视角往返、键盘选位、取消和攻击通过。后续日常验收只跑 HD，保留切换入口。
- [x] [手牌让位与移动命中](../../../examples/HandCanvas/Duel.md#抽牌让位与移动命中) 在 M4 原生 HD 和 4K 窗口验证抽出合拢、落位提示、棋子移动中选取及跨侧松手。实体输入未验。
- [x] [HandCanvas 对战桌](../../../examples/HandCanvas/Duel.md) 在 M4 原生 HD 与 4K 验证扇形握牌、悬停、取消、召唤独立棋子、攻击、换回合、双亡和重开。
- [x] 验证[八张动态手牌](../animated-hd-hand/tasks.md)与 [HD、4K 原生画布](../card-gpu-capture/tasks.md)，默认 HD，保留低分辨率回归入口
- [ ] 分层制作角色动作与前后景，验证大幅特写中主体动画、清晰度与遮挡
- [x] [HandCanvas 续玩与缩图](../../../examples/HandCanvas/Collection.md) 在 M4 原生 HD 与 4K 验证跨进程存档、恢复后的下一次出牌、八槽动效边界及四幅插画的缩小取样误差。
- [x] [SOLAR 锦鲤与前景浪峰](../../../examples/HandCanvas/README.md#金鳞入水) 在 M4 原生 HD、4K 对照胸鳍摆动、鳞纹、入水遮挡和关闭手势中的键盘隔离。主龙与后景仍使用原有插画。
- [x] [ECLIPSE 原生特写](../../../examples/HandCanvas/README.md#月蛾与日蚀) 在 M4 的 HD、4K 验证前景四翼运动、鳞纹细节、后景遮挡、整帧循环及关闭手势防穿透。主体骑士仍为原画。
- [x] [HandCanvas 实时手牌与特写](../../../examples/HandCanvas/README.md#动态特写) 在 M4 原生 HD、4K 检查八张叠牌逐槽运动、画外稳定、TIDE 盘面与吊坠遮挡及四幅局部插值对照。独立高分辨率角色原画仍待验。
- [x] [HandCanvas 动态特写](../../../examples/HandCanvas/README.md#动态特写) 在 M4 原生 HD 和 4K 窗口验证四幅图的局部动效、静止区域、六秒循环采样和关闭后牌桌复原。每幅底图为 625×625。
- [x] CardBattle 以稳定 ID 支持选牌、拖放、取消、出牌和重放，验证重叠与空手牌
- [x] 验证 macOS 原生窗口、指针捕获、合成输入和 GPU 回读，见 [窗口记录](../card-hand-window/tasks.md)
- [x] [HandCanvas](../../../examples/HandCanvas/README.md) 在 M4 横竖屏原生窗口回读，验证双窗口焦点、动态安全区、整像素叠牌边界和应用内合成拖放
- [x] [HandCanvas 原生 HD 与 4K 窗口](../../../examples/HandCanvas/README.md) 在 M4 回读四角和叠牌边界，验证重复按下、焦点恢复与交易一致性
- [ ] 用实体鼠标、触摸和键盘复验焦点切换、横竖屏与真机自动安全区，另验 4K 显示器上的完整呈现
- [x] 通过 Agent CLI 生成可撤销的多物件 Prefab，验证保存后重新加载
## 2. 渲染与 UI
- [x] 主程序 demo 默认 HD，[分段渲染](../hd-display-profile/tasks.md)实测 HD 和 4K，像素尺寸通过显式参数选择
- [ ] 将独立 2D、3D 示例的画面设计与高分辨率输出分开验收，保留 HD、4K 原生截图与镜头配置
- [x] [主仓固定模板取景](../../../examples/SceneProof/README.md) 在 M4 上完成 2D 新美术与 3D 原软光栅的 HD、4K 输出、回读和镜头核对。独立仓当前版本与交互窗口另验。
- [x] Demo2D 和 Demo3D 以当前 Wang 分别生成可复验的非黑 PNG
- [x] [HandCanvas 共用交互](../hand-canvas-navigation/tasks.md)复用 Canvas、RectTransform 和 EventSystem 适配手牌、背包和商店，物理输入另验
- [x] [ChronoArena 原创角色](../../../examples/ChronoArena/FullBody.md) 在 M4 HD 验证 29 关节、9 段动画及动态投影，保留 480 步战斗回放。实体输入与持续 120 Hz 仍待验。
- [x] [MMD 资源](../../../docs/mmd-models.md) 通过 `be asset mmd` 显式选择动作与贴图。场景探针验证 PMX、PMD 随侧车移动后仍能按 GUID 加载，错误资源保留已有缓冲。完整编辑器窗口操作另验。
- [x] [Live2D 资源检查](../live2d-asset-runtime/tasks.md) 在 macOS 验证 5 个声明文件、500 ms 参数采样及 11 个无效输入。未加载 Cubism Core。
- [x] [VFXGraph 项目编辑](../vfx-graph-runtime/tasks.md) 经 `be asset vfx` 预览并按原摘要提交。相同事件、种子与 tick 下粒子数从 42 变为 20，提交结果与预览一致，11 个无效输入被拒绝。
- [ ] 验证桌面三宿主、手机和 Web 的实际输入与渲染，分开记录
## 3. 可选库
- [x] [可选包目录](../../../docs/optional-packages.md) 对齐 `be package list`、`plan`、`verify`，共 40 个别名、41 条记录，`PlayerPaths()` 列出 24 个本地候选。临时项目按候选锁导入 MMD、Tiled 和 UI 预设，VM 与 native 各 3 项通过。
- [x] [独立 WBC 样本](../../../docs/player-modules.md#独立包的-wbc-复验) 先前在 M4 验证 VFXGraph 112/112、SRP 119/119、APV 111/111、Live2D 110/110 个方法。源码 VM 与对应的独立 WBC 程序输出一致。未用本轮随包编译器重测这四项。
- [x] [Player 模块裁切](../../../docs/player-modules.md#四库进入-player-的实际对照) 验证四个直接声明、六条锁记录，中档保留八个库文件，高档移除唯一调用方后不再携带这些库。更新检查拒绝重新引入被裁切的模块。
- [x] [IDE 适配器](../ide-integrations/evidence.md) 验证 VS Code 与 OpenIDEA 的结构化启动参数、中文路径及行列定位。未启动实际 IDE。
- [x] 独立 Wang Steam 客户端绑定验证缺库、生命周期、回调泵
- [ ] 验证具有授权的 Steam 账号实连与事件订阅
- [x] 用 Git 标签和锁组合 Tween、Camera2D、Input、Inventory，验证领牌与动画
- [x] [四库独立增删](../../../examples/optional-gameplay/README.md) 按原锁逐个移除与恢复，八个状态在 M4 验证锁记录和 VM、native 功能
- [x] [本地五仓源码对照](../../../examples/optional-gameplay/Ownership.md) 严格检查通过 13 个入口，配置交易与领牌回放在 VM/native 各 6 项，AOT 与 VM 输出一致。
- [ ] 跟进四库及 wang-json 锁定版本在完整组合下的 11 条严格所有权诊断
- [x] [四库领牌回放](../../../examples/optional-gameplay/README.md#多次领牌回放) 用未改动的锁验证满包重试、同一步短按和两种显示采样，VM 和 native 各 110 步。独立检查仍报上述 11 条。
- [ ] 以卡牌、平台跳跃、3D 动作和策略模拟验证存档、状态机、AI 导航、镜头、资源加载与回放
- [ ] 检查各独立仓的许可证、示例和 VM、native、AOT 结果后再标为正式支持

## 4. 工具链与安装
- [x] [Wang 源码提交](https://github.com/neko233-com/wang-mig/commit/7d7f4a07fc5cff40afc58028ca2d2ea3947282f3) 已推送，包含桌面有界文件读取与并行下载。记录[随包 Release 编译器](../../../docs/optional-packages.md#工具链与插件下载)的独立二进制摘要。
- [x] [WangFetch 本机回环](../../../docs/plugin-downloader.md#如何复验) 在 M4 隔离客户端 PATH，3 项请求去重为 2 个库，并发峰值 2，首次共 4 个 HTTP 请求，复用与复核新增 0 个。恢复工具路径后，消费工程 VM 与 native 均输出 `two-packages-46`。
- [ ] 在 Windows 和 Linux 原生宿主验证插件传输、离线复用与消费工程，分别记录系统依赖和实际结果。
