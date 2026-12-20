# 从 GLB 模型到可安装的原生场景

[主模型](../assets/models.scene.json)和[夜间模型](../assets/models-night.scene.json)各引用一个本地 GLB。节点按 meshIndex 选择壳体、面罩、眼睛、光环、翼片、反光、核心和底座，地面是引擎图元。主角旋转，点击或空格进入停转状态；此时替换 GLB，可以直接看出轮廓变化。模型和生成脚本为本仓原创，重建用 `node tools/examples/orbit.mjs`，普通改色、改姿势不运行此脚本。

## 最少读取、最小改动

在 BlackEngine 根目录使用 pwsh 7.5+、Node 22.15+、Wang CLI。先确定资源组与引用位置，无需读取二进制或生成文件：

```powershell
pwsh -NoProfile -File tools/read-graph.ps1 assets/models.graph.json -Inspect -AssetGroup main
pwsh -NoProfile -File tools/read-scene.ps1 assets/models.scene.json -InspectModels
pwsh -NoProfile -File tools/read-graph.ps1 assets/models.graph.json -Impact arena
pwsh -NoProfile -File tools/cook-graph.ps1 -Graph assets/models.graph.json -Inspect
pwsh -NoProfile -File tools/live-graph.ps1 -Graph assets/models.graph.json -Launch
```

- 只调位置、尺寸、朝向、颜色、材质层时，按 id 修改对应场景行。例：调眼睛颜色只改 id 4 的 rgb。已开启 tint 的节点还会受到组颜色和当前行为行覆盖。id 是节点身份，不是数组下标。
- 换造型时导出新 GLB，保持原网格顺序或同步调整 meshIndex。可先写临时文件，再同目录原子更名。只改模型字节，无需碰图清单或场景。坏模型、悬空索引和中途保存不覆盖最后一代。多个文件分步保存不是一次事务；先写好新依赖，最后交换场景引用。
- 嵌套依赖以内容哈希进入场景缓存键。GLB、导入器或场景改动会使相关场景重新烘焙，不会要求音效和贴图重新导入。签名发布、按需组装和缓存回滚沿用 [BE4](bundles.md)。按字节切块，不是按物件切块；插入顶点导致后续偏移时，多块可能同时变化。

## 可编辑模型工程

```powershell
$project = Join-Path (Split-Path (Get-Location).Path) 'Orbit 示例'
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo3d -ScenePreset models -Project $project
& ../BlackEngine-Editor/dist/BlackEngine-Editor.exe --engine (Get-Location).Path --project $project
pwsh -NoProfile -File tools/player.ps1 windows -Graph "$project/assets/game.graph.json" -IconSvg "$project/assets/icon.svg"
```

目标目录不能存在。两套[官方模板](projects.md)均可使用 `-ScenePreset models`；默认仍为 behavior。Scene 和 Live 编辑附带的模型场景，Play 运行模板游戏，二者不是同一套逻辑。新建工程没有引擎或上游 Demo 的 gitlink。

Editor 的 Scene 视图由纯 Wang 的 wang-gui 直接绘制带深度的三角形，不调用离线转换器。层级选择后可编辑变换和基础色，撤销、重做和 Agent 修订检查保持有效。视图用正交相机，不展示完整材质或行为；模型单独改动后在 Scene 手动重载，Live 自动跟踪。Editor 的模型读取条件更严格（包括 ASCII 路径、≤32 KiB 的 ASCII JSON 块），详见同级 BlackEngine-Editor/README.md。

## 导入契约和边界

```json
{"id":4,"name":"light","mesh":"models/orbit.glb","meshIndex":2,"rgb":"69FFEC","position":[0,1.8,0],"scale":[1,1,1],"layer":0,"spin":true,"tint":false}
```

- 这里使用 [Khronos glTF 2.0](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html) 的**静态几何子集**，并非完整验证器。mesh 指向相对场景文件的 .glb，路径分隔符为 /，禁止绝对路径、上跳、链接及外部 URI。单文件 ≤32 MiB，元数据 ≤2 MiB，单场景 ≤64 个不同模型且总计 ≤64 MiB。容器只接受一个 JSON 和一个内嵌 BIN。
- meshIndex 为 0..4095 的整数，缺省 0；不可用于内置图元。选择源 meshes 中的局部网格，导入其所有 TRIANGLES 图元；POSITION / 可选 NORMAL 为 float32 VEC3，支持交错步长、非索引、uint8/16/32 索引以及 glTF sparse accessor（属性与索引均可稀疏替换，含无 base bufferView 的稀疏索引）。缺失法线按面生成，法线经逆转置后归一化。由场景指定正缩放、绕 Y 轴的 yaw（弧度）、位移和旋转中心。
- 不转换 glTF 节点层级或源变换、源 UV、顶点色、贴图和 PBR 材质；使用 BlackEngine 的 rgb / layer 和[平面贴图](material-layers.md)。需要提前烘焙原节点变换。动画、骨骼、变形目标、normalized 整数属性、必需扩展及依赖压缩的图元不在支持范围。只校验导入所需的布局和数据，不认证无关字段。通用导入器不替代 [Wang 独立加载器](model-import.md)。
- 含模型时，Wang 生成相机、灯光、行为和图元；离线工具按节点顺序将几何写入 BE2，避免生成成千上万行源码。总三角形上限 65,536，含行为表时 65,533。运行时直接校验封装的 BE2 并上传 GPU，不重新解析 GLB。原生玩家执行 Wang AOT，不嵌 WebView。Web 使用 WebGPU；预烘焙模型路径不需 Wasm，旧图元 Web 路径另有 Wang Wasm 模块。
- 不把本地 SHA-256 当作发行签名。Windows 用 RCDATA 303，Android 为 assets/base.bemesh，Web 为 base.bemesh，iOS 为 Player/default.bemesh。显式给出 BaseScene 时，缺失或损坏必须拒绝。更新走已有的签名资源验证。

## 构建和验收

以下命令会重新构建；前两条在当前机器安装并测试。生产签名、远程更新源不是默认配置。

```powershell
pwsh -NoProfile -File tools/player.ps1 windows -Graph assets/models.graph.json -VerifyInstall
pwsh -NoProfile -File tools/player.ps1 android -Graph assets/models.graph.json -VerifyInstall
pwsh -NoProfile -File tools/player.ps1 ios -Graph assets/models.graph.json
pwsh -NoProfile -File tools/player.ps1 web -Graph assets/models.graph.json
node --test tools/model-import.test.mjs
pwsh -NoProfile -File tools/test-models.ps1 -Installed
pwsh -NoProfile -File tools/test-live-graph.ps1 -Models
pwsh -NoProfile -File tools/android/verify-mumu-models.ps1
node web/verify-browser.mjs dist/web build/web/models
pwsh -NoProfile -File tools/test-apple-bridge.ps1 -Models
```

2026-12-12 Windows x64 实测。主场景 13,586 个三角形，1,793,832 字节。安装和分发 EXE、APK、Web、iOS 导出包的 BE2 SHA-256 同为 `5A7940916CB75B6B17F8D0E73ABDE7E429A14FF52FD6CB6CB8CA3BF963470E5C`，另核对了贴图数组和音效库。夜间场景 16,658 个三角形，BE2 `C621B67E9C9512BB6DE142F585BB518A2A0DCA38E0E8478260FAE6A698A2E16D`。两个源 GLB 用 gltf-validator 2.0.0-dev.3.10 检查，各 0 错误、0 警告。Node 导入测试 37 项，PowerShell 额外 82 个反例。引擎套件解释器和原生各 780 项，109 文件、零 unsupported。

| 实际验证 | 结果及证据（本机 build/） |
|---|---|
| [Windows 安装](windows-player.md) | MSI SHA-256 `EF530EE120462611CB5BDD1AF90A9AE4C2AF7DEB563203E39CA849CD086763E2`。安装后 WGL 20 帧读回；相同相机、姿势和颜色仅换顶点，12,678 个像素变化。6 个已签坏包和 6 个本地坏包均未替换现役画面。windows/installed/models.json。 |
| Editor + wang-gui | RTX 5070 Ti 实测 3D 深度遮挡及 2D 控件叠加，两个模板项目均通过改色、撤销、旋转和原生 Live。见同级 BlackEngine-Editor/build/verify-models-final.log。 |
| 原生预览资源监听 | PID 107888，截断 GLB 保留画面，替换模型仅重烘 arena，状态 20、年龄 30、角度 15° 保留，恢复原模型后画面哈希相同。graph-preview/b549e68a40594aeebba0c9f3630519b0/report.json。 |
| [MuMu](android-player.md) | APK SHA-256 `F237E961C84A7DAC04155C668AB86FBB80052333BFDDE081377A20D08E04D2F6` 与设备端一致。独立开发包同进程仅换顶点改变 826,176 像素；拒绝已签 NaN 并离线重启。android-validation/report.json、android-models/pixels.log。 |
| [Edge](webgpu-web-validation.md) | 同页换模型、保留 id 20 与相位、GPU 准备失败回退、断网冷启动。web/models/webgpu-models.json。 |
| Apple | 导出资源哈希及 Windows MSVC 执行导出 C ABI 的 100,000 tick 通过。仅验证 BEPrepare 和行为调用，不等于 Swift、Metal、签名或实机验收。 |

Windows 更新器现以 .NET 扫描浮点极值与 NaN，再分三角形验证每个顶点的颜色和材质层，配对时复用层数。相同主模型在本机进程内重复校验约 17–35 ms（优化前约 1.9–2.1 s）；这是独立校验用时，不是帧耗时、冷启动耗时或整个更新耗时。安装版更新器 197 次请求的本地 HTTPS 压测通过，不替代发行源测试。
