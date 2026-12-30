# 验收审计：host-only、wang-gui、CLI/MCP、BuildWorld/Jenkins（2026-12-20）

本页归档 2026-12-20 各批次的运行结果、当时的工具链和验证缺口。不同批次的用例数不可相加。当前开发在宿主机原生进行，通过 [guard.ps1](../scripts/guard.ps1) 的 `Get-Wang` 选择本机 Release。历史 Kiri 记录只说明交叉环境的结果。本轮未重新执行这里的全量验证。

## 1. host-only Windows 测试与 Kiri Windows x86 替代

Linux 上 `scripts/test.ps1` 自动跳过并列出 15 个 `host-only: Windows` 测试文件：
`CanvasGl`、`Desktop`、`EngineFrame`、`Gdi`、`GpuDepth`、`GpuPost`、`GpuScene`、`GpuShadow`、`GpuUi`、`GraphicsBackends`、`RtProbe`、`TextFieldView`、`UrpPipeline`、`WindowText`、`WindowWin32`（`*.test.wang`）。这些测试直接依赖 Win32/WGL/D3D12/GDI 主机 ABI，Linux 上没有可执行宿主；`-IncludeHostOnly` 可强制尝试，但预期因缺 Windows ABI 失败，不用于 Linux 门禁。

可执行替代：`scripts/verify-kiri.ps1 -Scope Windows` 在 Kiri 容器内用 `x86_64-w64-mingw32-gcc` 编译 `scripts/kiri/windows-smoke.wang` 并以 Wine 执行 Windows x86_64 产物。既有 Mac mini（macOS arm64，Kiri 0.3.3 Linux VM）全量记录为 `status=passed`：`windows-x86-mingw-wine` 产出 `PE32+ executable (console) x86-64`，Wine 6.0.3 执行输出 `kiri-wine-ok total = 45`（rc=0），证据 `build/ci/kiri-macmini-all.json` 与 `docs/kiri.md`。本云主机 VM（Ubuntu 22.04，Kata sandbox）复核：`kiri 0.3.3` 无 rootless/免 cgroup 模式，Linux daemon 必须 uid 0 且需可写 cgroup2；嵌套 user+cgroup namespace 下 remount/新挂 cgroup2 全部 EPERM，`kiri raw run` 亦因 cgroup `/sys/fs/cgroup/kiri/<id>` 与 rlimit/ip_forward/netlink 权限失败；`verify-kiri.ps1 -Scope All -AllowBlocked` 输出 `status=blocked`，证据 `build/ci/kiri-vm-recheck.json` 与 `docs/kiri.md`。确切环境依赖：Linux 宿主可写 cgroup2（非只读/非嵌套 userns），或 macOS/Windows 上的 Kiri 自带 Linux VM；这属外部宿主权限项，不是未完成开发项。

## 2. wang-gui 非真实硬件项

- `pwsh -NoProfile -File tools/test-wang-gui.ps1 -SourceOnly`：通过（wang-gui git 包 9 个 Wang unit + editor 134 个 Wang unit 的 FFI/import 边界检查，无外语言桥/未审核动态库）。
- Linux x64 VM + X11 llvmpipe 实跑 `pwsh -NoProfile -File tools/test-wang-gui.ps1`：通过。wang-gui VM 测试 **53/53**、native **53/53**（0 unsupported）；`examples/hello.wang` AOT 产出 OpenGL `llvmpipe (LLVM 15.0.7, 256 bits)`，GPU 回读 `build/shots/gui/frame.png`（760×500，395 色）；`examples/mesh.wang` 深度遮挡与 UI 叠加通过，证据 `build/shots/gui/mesh.png`。
- 仅余真实硬件/桌面项：Windows 的 `multi_window_hwnd`/`studio_hwnd` 探针（脚本在 Linux 明确跳过）、Windows WGL/D3D12 真 GPU、macOS arm64 Cocoa/NSOpenGL 真机；均不在 Linux VM 可验证范围。

## 3. MCP / CLI / 文档残留旧引用

- 仓库无独立 MCP server/NDJSON/RPC 进程；`src/AgentCli.wang`、`src/tools/ToolRegistry.wang` 仅保留“无独立 MCP server”注释，`ci/test-ci.ps1` 显式断言已删除文件不存在。历史 `Mcp*` 文件不再存在。
- 引擎 CLI 新增 `wanglib [whm|lib|probe|callout|invoke-native]`，启动自动装载 `.whm`/gameplay `.wanglib`；`docs/agent-cli.md`、`docs/wanglib.md`、`docs/hot-reload.md` 已同步计数与命令。
- 旧 `build-lib --format` 默认 1 / 显式 `--format 2` hack 文案已清理：上游 wang 默认 2、`tools/build-wanglib.ps1` 不再传 `--format 2` 并校验 help 默认值 2、`tools/player.ps1` 去掉显式 `-Format 2`。`docs/ci-cd.md` 中 `hot` 阶段 runtime 测试数同步为 `WanglibRuntime 9`、11 个 Wanglib 文件合计 92。

## 4. BuildWorld 运行验证与 Jenkins 支持/兼容口径

- **Jenkins 支持/兼容口径**：CI 统一走 `neko233-com/buildworld` + `ci/buildworld/pipelines/*.pipeline.ts` + `ci/blackengine-ci.ps1`。BuildWorld 已实际跑通，即验证了 Jenkins 支持/兼容能力；后续不再反复验证 BuildWorld，只保留必要的运行验证入口（`ci/buildworld/verify-buildworld.ps1`、`plan-buildworld.ps1`、`register-projects.ps1` 与 `ci/test-ci.ps1` 静态审计）。原 `ci/jenkins/Jenkinsfile.*` 已迁移为 BuildWorld 流水线，仅保留为历史记录。
- **BuildWorld 运行验证（已执行，不再反复验证）**：2026-12-20 在 BuildWorld 源码目录 真实构建 `bin/buildworld` 与隔离 smoke 服务端（独立 SQLite/工作区，端口 18765），完成 `bin/buildworld --help/version`、`GET /api/health`、登录、`verify-buildworld.ps1 -ServerUrl`（8/8 流水线 `valid=true`、108 checks/0 failed）、`plan-buildworld.ps1`（24 项目 0 failed，3 个 release 编排器）、24 项目幂等注册、`BlackEngine-linux-dev` 真实 builtin build 成功（shader-lint 1m6.88s）与 release 空选择按预期失败。长期生产实例/分布式 Worker/Windows/macOS/iOS/Android 真机调度属外部环境项（见 `docs/ci-cd.md` §8），不重跑本 VM 一次性验证。

## 5. 最终复跑记录（2026-12-20，`wang` release `ea821cc`）

- `pwsh -NoProfile -File scripts/test.ps1 -Jobs 4`：**all gates green**；interpreter **1187 passed / 0 skipped / 0 failed**；native **1187 passed / 0 failed / 0 unsupported**（171 files，含原 `BusinessOptional.test.wang` 的 `SpineProvider::Release`；空实现接口在 AOT 编译期生成运行时失败桩）；Linux 跳过 15 个 host-only Windows 文件。
- `pwsh -NoProfile -File ci/test-ci.ps1`：**221 passed / 0 failed**。
- `pwsh -NoProfile -File scripts/test-agent.ps1`：**13 passed / 0 failed**（`build/ci/agent-cli.json`）。
- `pwsh -NoProfile -File tools/verify-hot-update.ps1 -IncludeLive -IncludeSchema -OutDir build/ci/hot`：**passed steps=7 rejections=2 duration=124.3s**（`build/ci/hot/hot-verify-report.json`）。
- wanglib 三模式：11 个 `Wanglib*.test.wang` VM **92/92**、`--native` **92/92 0 unsupported**；Cranelift AOT `RoundTrip` 17 modules + `wanglib slice AOT driver: ok`（`build/ci/final-wanglib-aot.out`）。
- `tools/test-wang-gui.ps1`（Linux x64 X11 llvmpipe）：VM 53/53、native 53/53、GPU frame/mesh 回读通过；`-SourceOnly` 通过（详见 §2）。
- 日志：`build/ci/final-test-full.out`、`final-test-ci.out`、`final-hot-full.out`、`final-wanglib-aot.out`。

## 6. 增量开发验证（2026-12-20 晚，build-cache 迁移 / 资产库 / alpha 纹理 / 编辑器资源索引）

- **build-cache 迁移（P0）**：上游 `31c4676` 让缓存自动识别任意 `build-bin` 输出名、恢复 `-SlotWaitSeconds` 并迁移 6 个工具脚本；本提交 `74c1c54` 再迁移 75 个 host ps1（scripts 7、tools 9、editor 59），`editor/tools/test-editor-contract.ps1` 随 `aacd520` 迁移；`tools/demo-player/build.ps1` 因 `--mode app` 产出 MSVC 对象 `game.obj` 保留直调。Linux VM 实测：`scripts/test-build-cache.ps1` PASS（`firstMs=6228` / `hitMs=116`，源码/参数失效、损坏修复、Force/NoCache、LRU prune 全过）；`tools/test-scene-matrix.ps1 -Count 1024` PASS（560ms）；`tools/test-asset-library.ps1` PASS（VM 11/11、native 11/11、`png=196947 audio_frames=7680`）；全仓 452 个 ps1 AST 解析 0 bad。Windows/GPU 专属脚本仅静态 AST 核对。
- **官方资产库（P1）**：`wang-obj` MTL + `materials` 输出、`wang-tiled` TMX/CSV + `renderOrder` 输出；wang-obj 6/6、wang-tiled 4/4、根 `OfficialLibraries.test.wang` 8/8（均 VM+native）；AOT smoke 与 `tools/test-text-asset.ps1`（`ok:true rejections:11`）通过。未覆盖格式边界（纹理贴图映射、tileset/base64/polygon、XML DTD）已在 `packages/*/README.md` 明示。
- **纹理/网格**：`tests/TextureBc7.test.wang` 8/8、`tests/TexturePack.test.wang` 7/7、`tests/MeshSimplify.test.wang` 3/3（均 VM+native）；AOT smoke BC7 RGBA `tex_ok=true bytes=112`、MeshSimplify `mesh_ok=true tri=1`。设备侧质量预算校准属外部真机项。
- **编辑器资源索引接线**：`editor/tests/LibraryIndex.test.wang` 3/3 VM+native；`wang check editor/src/main.wang` ok（186 modules / 3898 funcs / 345 structs）；Linux 持久化/重启加载探针 `persisted:true entries:3 revision:3`；`editor/tools/test-editor-contract.ps1` 增加 index 断言但 Windows 整窗未在本 VM 实跑；Linux `Sys.FsSetRoot` 在 VM 路径返回 `SandboxViolation`，故持久化在 Linux 走 `host.WriteText`，Windows 原子分支待真机验证。
- **最终回归**：`scripts/test.ps1 -Jobs 4` all gates green（interpreter 1210 passed / 0 skipped / 0 failed；native 1210 passed / 0 failed / 0 unsupported，174 files）；`ci/test-ci.ps1` 221/0；`scripts/test-agent.ps1` 13/0。日志 `build/ci/final2-*.out`。

## 7. 第二批增量验证（2026-12-20 深夜）

- **Quat（`b02767f`）**：`tests/QuatMath.test.wang` 12/12 VM+native；`tests/CoreMath.test.wang` 8/8 回归；覆盖单位元/结合律、X/Y/Z 90° 与 Mat4 对齐、Euler↔Mat4Trs、归一化/逆、slerp 端点/中点/反平行、Mat4↔Quat 往返、零轴/零长度安全。
- **asmdef CLI（`9d030ac`）**：`tools/test-asmdef.ps1` `ok:true modules:4 rejections:10`；`tests/AsmdefCli.test.wang` 4/4 VM+native；`tests/Asmdef.test.wang` 15/15 VM+native；坏目录/未知动作/缺参/门禁拒绝 non-zero 实测。
- **OBJ MTL（`fa3cd9d`）**：`tools/test-text-asset.ps1` `ok:true objTriangles:2 tiledUsed:3 rejections:12`；读取同目录 MTL 并报告材质/缺失/未定义，拒绝 `../` 路径；4 资产/4 GUID。
- **UI 字形缓存（`eed27d1`）**：`tests/UiGlyphCache.test.wang` 6/6 VM+native、`UiBatch` 9/9、`UiText` 3/3、`CanvasSystem` 11/11；`scripts/bench.ps1 -SkipInterp -Frames 3` 5000 项约 -10~15%，1000 项噪声区间重叠；软件像素写入未消除、GPU 文字 mesh 合批仍 blocked。
- **最终回归**：`scripts/test.ps1 -Jobs 4` interpreter **1232 passed / 0 skipped / 0 failed**，native **1232 passed / 0 failed / 0 unsupported**（177 files）；`ci/test-ci.ps1` **221/0**；`scripts/test-agent.ps1` **13/0**；日志 `build/ci/final4-full.out`、`final4-text.out`、`final4-asmdef.out`、`final4-ci.out`、`final4-agent.out`。
- **外部/后续项**：Windows 原生宿主与 GUI 整窗、macOS arm64 真机、Kiri/Windows 交叉套件只在外部容器；UI 缩放/alpha 字形与 GPU 合批需真机 GPU；`.assetbundle` 已有 JS BAB1 实现（见 `docs/assetbundle.md`）但未接 Wang 流压缩；小游戏 runtime Manager 与 `asset-plan.json` 自动生成由并行车道 `00b24d7` 补齐；其余见 §8。

## 8. 第三批增量验证（2026-12-20 晚）

- **ImageIo AOT PNG（`1576b60`）**：`SavePng` 改用平衡递归 `JoinRange`（去 `List.Join`）；`tests/ImageIo.test.wang` 2/2 VM+native；落盘 `build/shots/image-io-aot.png`（656 B）、`image-io-1x1.png`（72 B）、`image-io-black.png`（268 B）；`src/ui/UiValidationProbe.wang` 注释同步。
- **wang 并行车道第一批（`d3847bb`、`404340e`）**：checker 显式拒绝递归 generic class 声明（`E_GENERIC_CLASS_DECL`）与实例隐私；运行时能力门禁 backstop `E_MODULE_DENIED`、确定性 replay 帧摘要、analysis edge/allocation 归因（`ProfileEntry` module/start/end、`heap_alloc_count`）及多包契约测试。`cargo test` 定向集成测试 37+、`wang-core --lib` 355 passed/1 ignored、`wang-cli` 1、`wang-embed` 2 全过；新增 5 个 Wang 测试文件 VM+native 全过；提交 `d3847bb`、`404340e` 并推送（`main=404340e`）。
- **UI 触摸手势（`0d439ec`）**：新增 `src/ui/Gesture.wang` 确定性状态机（tap / long-press / drag / pinch 缩放 / 双指旋转；时间/坐标由调用方注入，惯性复用 `ScrollView.SvStep`）；`tests/Gesture.test.wang` 15/15 VM+native，邻接 UiEvent/UiScrollView/UiValidation/WorkspaceGestures/WorldInput 回归全绿；`docs/ui-validation.md` 标记 implemented（未接 CanvasSystem 输入管线仍写未验证）。
- **Prefab YAML asset（`f227a70`）**：`Doc` 增加平行 `assets`，`SceneIoYaml` 仅对非空 asset 输出转义 `asset:` 行，新增 `PrefabFromDoc` 把路径带入 `PrefabEntity.asset`；`tests/Prefab.test.wang` 13/13、`SceneYaml` 4/4、`EditorIo` 5/5 VM+native；YAML 改 asset -> apply 触发 `assets_swapped=1`、旧 handle refs=0、重复 apply 幂等。`docs/prefab.md` 标 done。
- **PhysicsCore 四元数插值修复（`8a83544`）**：新增 `QuatFixedNormalize`（整数 isqrt）与 `QuatFixedNlerp`（最短弧、端点逐位保真），`Interpolate` 的 `Rotation3` 改走 nlerp 修复中点非单位与反向端点对消；`tests/PhysicsCore.test.wang` 16/16 VM+native；`docs/physics-core.md` 同步（真 slerp 仍 planned）。
- **编辑器 YAML 存读接入（`5091e4b`）**：`SceneIoYaml` 增加 `IsYamlPath/IsYamlText/DocSaveAny/DocLoadAny/DocFromAnyText`；`EditorSave/EditorLoad/EditorLoadText` 支持 `.yaml/.yml` 与内容自动分派，行格式默认字节行为不变；`tests/EditorYaml.test.wang` 5/5、`SceneYaml` 4/4、`EditorIo` 5/5 VM+native；`docs/scene-format.md` 标 done。
- **SRP 真实处理器（`5b0da4d`）**：`copy` live 真实读源文件并落盘、`compress` 用 `wang-lz4` 真实压缩并封 `BE-LZ4-1\n<origLen>\n<packedLen>\n` 自描述头（live 落盘、dry-run 不读不写、路径防逃逸/链接拒绝/失败显式）；`strip` 改为诚实 `[blocked]` 拒绝（不再 ×9/10 假算），`can_strip=false`；`tests/Srp.test.wang` 11/11、`tests/SrpLive.test.wang` 6/6 VM+native；`docs/srp-build-pipeline.md` 更新。
- **SpatialIndex BVH（`26d8d3f`）**：`SpModeBvhCode()` 正名 + `SpModeBvhPlannedCode()` 兼容别名；确定性按最长轴/质心中位分裂 BVH 后端接入 Broadphase 全套门面与 snapshot/restore；`tests/SpatialIndex.test.wang` 15/15 VM+native；2D 1000 对象 pairs=4737、BVH comparisons=31527 vs brute=499500（<1/2 断言）；BVH/SAP/树/brute 候选对逐 key 相等；`docs/spatial-index.md` 标 done。
  - 当前唯一源码已迁至 `packages/BlackEngine-SpatialIndex/src/SpatialIndex.wang`；上面的历史测试路径与提交证明保持不变，原测试逻辑仍在根 `tests/SpatialIndex.test.wang`。
- **PackageManager 安装落盘（`3dcc56d`）**：`PublishInstall` 将缓存纯 Wang 复制到 `Assets/Plugins/<name>`（跳过 `.git`、1024 文件/64 MiB 预算、符号链接/非法名拒绝、同根 staging+rename/backup 原子替换、失败清理）；`Cli.wang` add/update/remove 接入并修复 `ArgValue` 类型；`tests/PackageManager.test.wang` 8/8、`tests/PackageInstall.test.wang` 8/8、`PackageClone` 4/4 VM+native；`docs/package-manager.md`/`docs/unity-parity.md` 同步。
- **最终回归**：`scripts/test.ps1 -Jobs 4` all gates green（interpreter **1277 passed / 0 skipped / 0 failed**；native **1277 passed / 0 failed / 0 unsupported**，182 files）；`ci/test-ci.ps1` **221/0**；`scripts/test-agent.ps1` **13/0**；日志 `build/ci/final6-full.out`、`final6-ci.out`、`final6-agent.out`。并行车道 `00b24d7`（SmartPack plan 自动生成 / 小游戏 runtime Manager / importer 摘要）已合并入远端并纳入本轮回归。
- **未验证/外部项**：Windows/macOS 原生宿主与 GUI 整窗、真机 GPU、Kiri 需可写 cgroup2、Android/iOS 工具链；SRP 真实签名/平台 SDK 与 strip 仍 blocked/planned；Gesture 尚未接主输入管线（标未验证）。

## 9. 第四批增量验证（2026-12-20 晚）

- **Perf 火焰图（`616eb05`）**：`tests/PerfDebugger.test.wang` 9/9 VM+native；折叠栈 4 个 metric 正确、ASCII 宽度 20/行数 10 条精确条形、`width=999→80`、`maxRows=2` 截断、空 profiler 稳定输出、双跑逐字节一致。
- **AssetBundle（`17a62bb`）**：`tests/AssetBundle.test.wang` 6/6 VM+native；Wang 编码 demo 向量 = JS 编码 372 字节完全一致；JS 向量经 `AbParse/AbRead` 2 条正确；Wang 产物经 `minigame/runtime/asset-bundle.js` `openAssetBundle().verify()` 通过；拒绝坏名/坏路径/重复/截断/坏魔数/版本 2/超头长/篡改 payload/多余尾字节/坏 JSON/缺字段。
- **BC1（`329f95b`）**：`TextureBc.test.wang` 13/13、`TexturePack.test.wang` 10/10 VM+native；覆盖全不透明/全透明/混合 punchthrough/阈值边界/双色调分类/双跑确定与 bc1 alpha mip 链。
- **VirtualCamera（`a30f609`）**：`VirtualCamera.test.wang` 16/16 VM+native；Noise 关闭归零/限幅/seed 差异、ClearShot 中点/中断续接/零时长瞬移、StateDriven 注册切换未知键回退、Timeline clamp/跳转重算/空表、30 帧扩展双跑逐位一致。
- **WAV（`f0f8e5d`）**：`AudioWav.test.wang` 11/11 VM+native；8/16/24/32-bit 单/双声道 Q15 精确值、L/R 交错、坏 magic/截断/float/坏位深拒绝、文件往返、双跑一致；现有 Audio* 回归 43/43。
- **Component（`6381dee`）**：`Component.test.wang` 7/7 VM+native；签名排序/去重/计数/实体列表、detach 后签名刷新、强类型 Camera getter 与属性袋同步。
- **PNG（`782a3d5`、`2ee797d`）**：`PngLoad.test.wang` 14/14、`ImageIo.test.wang` 2/2、`VisualVerify.test.wang` 8/8、`UiValidation.test.wang` 6/6 VM+native；stored/真实 DEFLATE RGBA 往返、RGB type-2（SavePng 产物）经 `PngDecode` 回退解码、缺失/非 PNG/截断/坏 CRC（RGBA 与 RGB 回退）/预算（byte/work/output）/负预算、Image RGB 转换。
- **文档对账**：`HierarchyRows.test.wang` 8/8、`Console.test.wang` 1/1、`ConsoleInteractions.test.wang` 7/7、`Selection.test.wang` 7/7、`Marquee.test.wang` 5/5、`Trail.test.wang` 7/7（VM）核对后更新表格。
- **最终回归**：`scripts/test.ps1 -Jobs 4` interpreter **1330 passed / 0 skipped / 0 failed**，native **1330 passed / 0 failed / 0 unsupported**（185 files）；`ci/test-ci.ps1` **221/0**；`scripts/test-agent.ps1` **13/0**；minigame **98/98**；日志 `build/ci/final8-full.out`（全量）、`final7-ci.out`、`final7-agent.out`。
- **未验证/外部项**：Windows/macOS 原生宿主与 GUI 整窗、真机 GPU/Vulkan/WebGPU、Kiri 可写 cgroup2、iOS/Android 工具链、微信开发者工具真机、生产 CDN、原生玩家 PNG/AssetBundle 接线；`../wang` 并行车道仍有活跃改动，待稳定后收编。
