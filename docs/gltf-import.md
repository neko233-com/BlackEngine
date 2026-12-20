# glTF / GLB 资产导入校验

`packages/wang-gltf` 是官方 `neko233-com/wang-gltf` v0.3.0（tag `9fb5739`）的 vendored 副本，纯 Wang、零文件/网络 I/O：支持 glTF 2.0 JSON 与 GLB 2.0 容器、scenes/nodes（TRS/矩阵）、meshes/primitives、accessors（byteStride、归一化整数、sparse）、bufferViews/buffers、PBR 材质、纹理/图像/采样器、动画/蒙皮/相机、data URI、GLB BIN 与宿主提供的外部 buffer 解析。

离线核心工具：`src/tools/GltfInspect.wang`

```bash
wang build-bin src/tools/GltfInspect.wang --no-plugins -o build/gltf-inspect
./build/gltf-inspect/blackengine model.glb
```

- 参数：`<input.gltf|input.glb>`；外部 buffer URI 按输入文件所在目录读取（仅本地路径，缺失/截断/非法长度返回非零）。
- 标准输出单行 JSON：`format=blackengine.gltf-inspect/1`、`ok`、`input`、`container(gltf|glb)`、`version`、`generator`、`scene`、`scenes`、`nodes`、`meshes`、`primitives`、`vertices`、`triangles`、`materials`、`textures`、`images`、`samplers`、`animations`、`skins`、`cameras`、`accessors`、`buffers`。
- 坏版本/坏 JSON/坏 GLB 容器或缺失 buffer 以 `Invalid glTF` / `Invalid GLB` / `Invalid glTF buffers` 失败。

## 项目管线入口（推荐）

```powershell
pwsh -NoProfile -File ./tools/be.ps1 asset gltf PROJECT assets/models/hero.glb
```

- 输入必须是工程 `assets/` 下的 `.gltf` 或 `.glb` 普通文件，拒绝链接、`..`、`~` 结尾路径组件，单文件上限 64 MiB。
- 首次使用或 Wang 源码/wang-gltf 更新时自动把 `GltfInspect.wang` 以 native AOT 构建到 `build/gltf-inspect/blackengine`，随后复用缓存。
- 校验成功后自动执行 `asset-guid.ps1 -Action ensure` 补齐 `.meta` 侧车；校验失败不会写入任何 `.meta`。
- 标准输出单行 JSON：`format=blackengine.gltf/1`、`action=inspect`、`asset`、`guid`、`bytes`、`sha256`、`container`、`version`、`generator` 以及 tool 的全部计数摘要。

## 测试

```powershell
pwsh -NoProfile -File ./tools/test-gltf-asset.ps1
pwsh -NoProfile -File ./tools/test-cross-windows.ps1
pwsh -NoProfile -File ./tools/test-cross-linux.ps1
```

2026-12-20 macOS：`tools/test-gltf-asset.ps1` 对隔离工程中的外部 `.bin` glTF 与嵌 BIN `.glb` 校验成功（均 3 顶点/1 三角形）、`.meta` 补齐、重复检查 GUID/SHA-256 不变、`be asset verify` 3 资产/3 GUID；6 项拒绝（错误扩展名、`..`、目录/文件 `~` 结尾、缺失文件、坏 glTF 且不写 `.meta`）。Wang 单测 `tests/GltfOfficialPackage.test.wang` 覆盖 vendored 包 8/8 VM+native；交叉 suite 在 Windows PE + Wine、Linux ELF 与 macOS Mach-O arm64 三端输出一致（Windows 810,196 B/0.77 MB、Linux 143,200 B/0.14 MB、macOS 272,232 B/0.26 MB）。