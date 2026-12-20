# glTF / GLB 资产导入校验

`packages/wang-gltf` 是官方 `neko233-com/wang-gltf` v0.3.0（tag `9fb5739`）的 vendored 副本，纯 Wang、零文件/网络 I/O：支持 glTF 2.0 JSON 与 GLB 2.0 容器、scenes/nodes（TRS/矩阵）、meshes/primitives、accessors（byteStride、归一化整数、sparse）、bufferViews/buffers、PBR 材质、纹理/图像/采样器、动画/蒙皮/相机、data URI、GLB BIN 与宿主提供的外部 buffer 解析。

离线核心工具：`src/tools/GltfInspect.wang`

```bash
wang build-bin src/tools/GltfInspect.wang --no-plugins -o build/gltf-inspect
./build/gltf-inspect/blackengine model.glb
```

- 参数：`<input.gltf|input.glb>`；外部 buffer URI 按输入文件所在目录读取（仅本地路径，缺失/截断/非法长度返回非零）。
- 标准输出单行 JSON：`format=blackengine.gltf-inspect/1`、`ok`、`input`、`container(gltf|glb)`、`version`、`generator`、`scene`、`scenes`、`nodes`、`meshes`、`primitives`、`vertices`、`triangles`、`materials`、`textures`、`images`、`samplers`、`animations`、`skins`、`cameras`、`accessors`、`buffers`、`externalBuffers`（外部 buffer 计数）。
- 坏版本/坏 JSON/坏 GLB 容器或缺失 buffer 以 `Invalid glTF` / `Invalid GLB` / `Invalid glTF buffers` 失败。

## 项目管线入口（推荐）

```powershell
pwsh -NoProfile -File ./tools/be.ps1 asset gltf PROJECT assets/models/hero.glb
```

- 输入必须是工程 `assets/` 下的 `.gltf` 或 `.glb` 普通文件，拒绝链接、`..`、`~` 结尾路径组件，单文件上限 64 MiB。
- 外部 buffer 必须位于 `assets/` 内、为普通文件且无链接，拒绝绝对路径/盘符/`..`/反斜杠/空段/`~` 段，单文件与合计均不超过 64 MiB；GLB 携带外部 buffer 直接拒绝。
- 首次使用或 Wang 源码/wang-gltf 更新时自动把 `GltfInspect.wang` 以 native AOT 构建到 `build/gltf-inspect/blackengine`，随后复用缓存。
- 校验成功后自动执行 `asset-guid.ps1 -Action ensure` 补齐 `.meta` 侧车；校验失败不会写入任何 `.meta`。
- 标准输出单行 JSON：`format=blackengine.gltf/1`、`action=inspect`、`asset`、`guid`、`bytes`、`sha256`、`container`、`version`、`generator` 以及 tool 的全部计数摘要。

## 测试

```powershell
pwsh -NoProfile -File ./tools/test-gltf-asset.ps1
pwsh -NoProfile -File ./tools/test-cross-windows.ps1
pwsh -NoProfile -File ./tools/test-cross-linux.ps1
```

2026-12-20 macOS：`tools/test-gltf-asset.ps1` 对隔离工程中的外部 `.bin` glTF 与嵌 BIN `.glb` 校验成功（均 3 顶点/1 三角形）、`.meta` 补齐、重复检查 GUID/SHA-256 不变、`be asset verify` 3 资产/3 GUID；7 项资产拒绝（错误扩展名、`..`、目录/文件 `~` 结尾、缺失文件、坏 glTF、buffer URI `../` 穿越且不写 `.meta`）。Wang 单测 `tests/GltfOfficialPackage.test.wang` 覆盖 vendored 包 8/8 VM+native；交叉 suite 在 Windows PE + Wine、Linux ELF 与 macOS Mach-O arm64 三端输出一致（Windows 812,183 B/0.77 MB、Linux 143,824 B/0.14 MB、macOS 272,232 B/0.26 MB）。
## 场景导入预算校验

`tools/read-scene.ps1` 新增可选 switch `-InspectGltf`：遍历场景引用的全部唯一 `.glb` 模型，调用同一 `GltfInspect` native 工具校验格式/缓冲并汇总几何量，默认总预算 **2,000,000 顶点 / 4,000,000 三角形**（可用 `-GltfMaxVertices` / `-GltfMaxTriangles` 调整）。任一模型解析失败或汇总超预算在场景读取阶段直接拒绝（`GLB geometry inspect failed` / `GLB geometry budget exceeded`），不进入烘焙/渲染。

```powershell
pwsh -NoProfile -File ./tools/read-scene.ps1 -Scene assets/models.scene.json -InspectGltf
pwsh -NoProfile -File ./tools/cook-scene.ps1 -Scene assets/models.scene.json -OutFile build/player.bemesh -InspectGltf
```

`tools/cook-scene.ps1` 已透传 `-InspectGltf`（默认关闭以保持既有烘焙路径与测试不变）。`tools/test-gltf-asset.ps1` 追加场景预算断言（合法场景通过、顶点预算 2 拒绝 3 顶点、双模型三角形 2 拒绝上限 1、坏 `.glb` 拒绝），合计 10 项拒绝通过；`assets/models.scene.json` 实测 8 个模型 7,873 顶点 / 13,584 三角形通过并正常烘焙。
