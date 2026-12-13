# 场景编解码与顶点流组合回归

此处仅测 CPU 数据流。检查窗口输入、Wang 玩法和显卡实际回读见 [Windows 原生回放矩阵](windows-replay-matrix.md)。

在 BlackEngine 根目录以 PowerShell 7.5+ 和 Wang release CLI 运行，不打开窗口。每次生成唯一的 `build/scene-matrix/<ID>/`，只有全部断言通过才产生 `summary.json`。

```powershell
pwsh -NoProfile -File tools/test-scene-matrix.ps1
pwsh -NoProfile -File tools/test-scene-matrix.ps1 -Seed 233 -Start 78 -Count 1
```

默认 131072 个独立参数样本。第 i 个输入的键为 `(40503 × i + Seed) % 131072`；奇数乘数和 2 的幂互质，构成一个置换。脚本还用集合拒绝重复键。场景 X 坐标为 `(键 - 65536) / 64`，精确到六位小数内，保证不会仅凭 ID 区分样本。改变种子只改变遍历顺序，不另算新覆盖。可按失败区间缩小 Start 和 Count，二者之和不能超过周期。

## 实际检查

1. 从 [player.scene.json](../assets/player.scene.json) 取得相机、太阳和四个节点。每例取一个节点，改变位置、XYZ 旋转、非均匀正缩放、颜色和 FOV，经过 [scene_io](../src/editor/scene_io.wang) 的 v1 文本编码与解码。检查实体身份、可见性、颜色、变换和相机等字段，容许六位小数截断。这个中间格式不是原 JSON 的无损导出。
2. 在解码后配置 v1 不存储的 actor、材质层、spin 和 tint，调用 [scene_geometry](../src/player_geometry.wang)。检查 BE2 头的相机目标投影、光强和环境光，以及每个顶点的世界坐标、法线、颜色、枢轴和解出的标志。位置和法线参考值用标量逐轴旋转，不复用引擎矩阵函数；法线使用逆缩放并归一化。按网格类别独立核算每例 6、36、18 或 36 个索引顶点。
3. [Wang 探针](../tests/scene_matrix.wang) 用 `build-bin --backend native --no-plugins` 编译，每进程最多 1024 例。前 8 例同时在解释器和原生后端跑相同断言并核对区间摘要；两端重叠不计入额外样本。报告记录输入、编译器、探针与可执行文件哈希、各分片边界、键和及顶点数。

本机 2026-12-13 Windows x64：种子 233，128 个分片，**131072 例，3145728 个顶点**，探针与校验用时 15614 ms，不含编译。证据目录 `build/scene-matrix/46c8f340d2734a9b8ad7e18a04817ef2/`。单例复现 78 的键为 13739，双端均通过。

## 边界

这不是 13 万次安装、GPU 绘制或跨端端到端测试。仅覆盖正向单实体基本网格和 CPU 端顶点流，不验证 GLB、恶意输入、二进制发布或物理设备。调试时当前 native CLI 经嵌套 JSON 取值曾将 `[5.2,1,4.6]` 读成 `[5,1,4]`，解释器未出现。故脚本先用 PowerShell 读取真实 JSON，浮点参数按不变文化写为十进制字符串，Wang 用 `ToF64` 解析并抽查 5.2、0.9；不将此回归当作原生 JSON 小数兼容性证明。
