# AnimGirl 原生增量验收

2026-12-22，macOS Apple M4。相邻目录 BlackEngine-template-AnimGirl 读取本地提供的 AK-74M，源素材与输出图不随引擎分发。接口见 [FBX 角色](../../../docs/interface-lock.md#2026-12-22-原生-fbx-角色)。

## 通用导入器

从 BlackEngine 根目录用 PowerShell 7.7+ 复现。密集输入只跑原生。

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
Invoke-BeProcess $w @('test','packages/asset-library/tests/Fbx.test.wang','--strict') 60
Invoke-BeProcess $w @('test','packages/asset-library/tests/Fbx.test.wang','--strict','--native') 60
$b=Invoke-BeBuildBin $w 'packages/asset-library/tests/FbxDenseProbe.wang' 'build/fbx-dense-probe' -ExtraArgs @('--backend','native','--no-plugins') -RequireOwnership
Invoke-BeProcess $b.Exe.FullName @() 90
```

- VM 和 native 各 4 项通过。覆盖节点边界、截断、数组损坏、类型和静态投影。
- 原生检查通过 196,609 个节点和 65,537 个数组的组合，单数组 4,194,305 个元素，拒绝 8,388,609 属性声明。
- 单独构造每个数组仅一个字节的文档。1,048,576 个数组全部可读，多一个时明确报错且不发布节点。未实测 512 MiB 文件、1 GiB 数组解码、最大节点数量和峰值内存。网格展开、骨骼和打包工具另有独立约束。

## 真实模型

`pwsh -NoProfile -File ../BlackEngine-template-AnimGirl/run.ps1 -Mode import` 对 20,455,196 字节的主 FBX 交替执行完整、静态、静态、完整读取。仅计解析，不含 I/O、统计或网格构建。

| 路径 | 节点含虚根 | 数组 | 解码数组字节 | 两次解析 ms |
| --- | ---: | ---: | ---: | --- |
| Read | 134565 | 51481 | 68431916 | 2319.610，2329.394 |
| ReadMesh | 29707 | 396 | 45402688 | 1560.392，1548.712 |

静态读取平均耗时降低 33.1%。三次对照的 47 个原始批次、200,158 个三角形逐项一致。角色运行时用完整读取。排除重复描边后有 100,462 个三角形，27 张贴图、251 个矩阵槽，2 秒动画。额外 Wear006 仅单独校验。

`-Mode verify` 在一次窗口内读回 1920×1080 全身与特写，并确认动画、布料、相机、灯光和后处理各自改变像素。每组 24 帧预热，之后采 120 帧，抓图不计时。单角色关闭与开启后处理的整帧 P95 分别为 14.709 和 14.546 ms。五角色复用模型和布料，独立采样错相动画，P95 为 10.199 ms。开启后处理时提交 P95 从 4.288 增至 8.454 ms，呈现等待 P95 从 10.392 降至 1.863 ms。未测独立 GPU 时间、持续刷新、跨平台、异构角色和大型场景。
