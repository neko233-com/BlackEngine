# 3D 模型导入

下文介绍 Wang 加载器。要把 .glb 放进 Player、模板或热更新包，请用[离线静态模型导入](static-models.md)，两条路径支持的子集不同。

实现：`src/scene/ObjLoader.wang`。状态口径见 `docs/unity-parity.md`。

## 1. OBJ（首个格式）

OBJ 支持在无外部依赖的情况下读取文本几何。FBX 停止态预览见下文，glTF 蒙皮预检见 [glTF / GLB 资产导入校验](gltf-import.md)。

支持：

- `v` / `vn` / `vt` 记录。
- `f` 的四种索引写法：`v`、`v/vt`、`v//vn`、`v/vt/vn`。
- 负数（相对）索引：相对当前已读记录数解析。
- 多边形面按扇形三角化（n 边形 → n-2 个三角形）。
- 多个 object/group 合并为一个 mesh。
- 顶点去重：相同 `(v, vt, vn)` 三元组共用一个输出顶点，保留 OBJ 的共享顶点结构。

忽略：`#` 注释、`o`、`g`、`s`、`usemtl`、`mtllib`。缺失 `vt`/`vn` 时分别补 `(0,0)` / `(0,0,0)`。

确定性：输入顺序决定输出顺序；不读钟表、不读随机源。

## 2. 验收

| 项 | 状态 | 证据 |
|---|---|---|
| 四边形 → 2 三角形、positions/uvs/normals/indices 数量 | done | `tests/ObjLoader.test.wang` 6/6 |
| 负索引解析 | done | 同上 |
| 无斜杠面的默认 uv/normal | done | 同上 |
| 共享顶点去重 | done | 同上 |
| 空输入 / 只有注释 | done | 同上 |
| 双跑确定性 | done | 同上 |
| 解释器 + native AOT | done | 均通过 |

## 3. 未做

- 骨骼/蒙皮、材质（MTL）、多材质子网格：planned。
- glTF 2.0 已落地基础网格导入：`scene/GltfLoader.wang`，内置 json 解析 JSON，BIN chunk 以 hex 传入；accessor 支持 FLOAT / UNSIGNED_SHORT / UNSIGNED_INT / UNSIGNED_BYTE 与 SCALAR / VEC2 / VEC3 / VEC4，bufferView 支持紧凑与 `byteStride`；读取第一个 mesh 的第一个 primitive 的 POSITION / NORMAL / TEXCOORD_0 / indices。f32 用算术解码（符号/指数/尾数 + `Math.Pow`）。运行时入口同时提供 `GltfLoadGlb(glb_hex)`（解析 GLB 2.0 JSON/BIN chunk 后转 `GltfLoad`）；属性与索引 accessor 均支持 glTF sparse substitution（含无 base bufferView 的稀疏 accessor）。材质、多个 primitive、Draco 仍 planned。

## 4. 停止态 FBX 动画预览

可信项目的资源浏览器可打开带内嵌动作的二进制 FBX 7400。面板初次打开停在第 0 秒，可以播放、暂停、拖动时间轴和用方向键步进。预览直接采样骨骼和蒙皮顶点，以无贴图模式绘制。首尾姿态共用同一取景范围，拖动时保持镜头位置和缩放。文件限 16 MiB，展开后限 65,536 顶点。

无窗口预检也支持模型和动作分开的 FBX。模型含内嵌动作时可省略 `-Motion`。

```powershell
pwsh -NoProfile -File ./tools/model-import-fbx.ps1 -Model ./hero.fbx -Motion ./run.fbx -SampleSeconds 0.25
pwsh -NoProfile -File ./tools/test-model-import-fbx.ps1
```

预检使用同一套 Wang 解析与蒙皮逻辑，单文件限 64 MiB，展开后限 300,000 顶点。JSON 返回几何计数、文件 SHA-256、动作名、时长和指定时刻的首顶点坐标。静态 FBX 只返回几何统计。两种入口均只读取资产，不执行项目脚本或写入 `.meta`。ASCII、其他 FBX 版本、多个动画栈或层，以及无有效蒙皮绑定的动作会报错。

macOS arm64 上已用二进制 7400 夹具验证实际姿态、暂停计时、稳定取景、源文件保留，以及拒绝多个动画栈。另用本机暂存的 UnityChan 1.4.0 模型分别采样跑步和待机，两段均读取到 48,168 个展开顶点和 223 个骨骼矩阵槽位。
