# 3D 模型导入

下文介绍 Wang 加载器。要把 .glb 放进 Player、模板或热更新包，请用[离线静态模型导入](static-models.md)，两条路径支持的子集不同。

实现：`src/scene/ObjLoader.wang`。状态口径见 `docs/unity-parity.md`。

## 1. OBJ（首个格式）

Unity 常见模型格式中，OBJ 是纯文本、最容易无依赖实现的；FBX 是二进制私有格式，glTF 是 JSON + 二进制块，都按后续车道处理。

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
- FBX：二进制私有格式，暂不计划在本机无 SDK 情况下实现。