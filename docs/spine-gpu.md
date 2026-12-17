# Spine 4.3 的可选 GPU 蒙皮

[spine_gpu.wang](../src/business/spine_gpu.wang) 在 Windows x64 上通过 WGL 创建独立的隐藏 OpenGL 上下文。需要支持 OpenGL 4.3、双精度计算着色器和着色器存储缓冲区的硬件驱动。初始化或调度失败会返回错误，调用方可以显示 `device.error`。此模块不会自动转到 CPU。

## 数据流

1. 用 [Spine 4.3](spine43.md) 的 `bounded_load` 和 `atlas_load` 读取骨架与图集。调用 `gpu.prepare(skel, sheet, capacity)` 一次，检查 `plan.ok`。它用现有导入规则校验绑定姿态，按绘制顺序打包区域四角、普通网格和加权网格的局部坐标。更换附件、骨架拓扑或图集后需要重建。
2. 用 `gpu.open(plan)` 打开设备。着色器和三个缓冲区跨帧复用。静态附件只上传一次，另两个缓冲区分别存放骨骼矩阵与输出顶点。
3. 每批先 `gpu.reset(device)`。CPU 完成动画采样后调用 `spine.pose_update_world`。每次 `gpu.push_pose` 复制一组世界矩阵和实例平移，随后即可复用或更新姿态。不同实例可处于不同动画时间。
4. `gpu.dispatch` 一次提交整批实例。每个计算线程处理一个顶点，按权重累加骨骼仿射变换，再应用实例平移。同步读回后，`gpu.coordinate(device, instance, vertex, axis)` 返回世界坐标，`axis` 取 0 或 1，分别表示 X 和 Y。所有索引从零开始。
5. 同一线程用完后调用 `gpu.close(device)`，释放私有上下文、窗口、设备上下文和宿主缓冲区。关闭可重复执行。打开与调度都会尝试恢复原 WGL 上下文。

下面的片段放在 `src/tools/` 下的 Wang 调用方中，假设已有 `skel`、`sheet` 和已采样的 `pose`。连续播放时将准备和开关设备的步骤放在帧循环之外。

```wang
import "../lib/spine43.wang" as spine;
import "../business/spine_gpu.wang" as gpu;
```

```wang
let plan = gpu.prepare(skel, sheet, 128);
if (!plan.ok) { Panic(plan.error); }
let device = gpu.open(plan);
if (!device.ready) { Panic(device.error); }

gpu.reset(device);
spine.pose_update_world(pose, skel);
if (!gpu.push_pose(device, pose, 0.0, 0.0) ||
    !gpu.push_pose(device, pose, 32.0, 0.0) ||
    !gpu.dispatch(device)) {
    gpu.close(device);
    Panic(device.error);
}
let x = gpu.coordinate(device, 1, 0, 0);
let y = gpu.coordinate(device, 1, 0, 1);
gpu.close(device);
```

## 输出与边界

- 第 `i` 个附件占用 `[plan.starts[i], plan.starts[i+1])`。区域依次输出左下、右下、右上、左上四角。网格保持原顶点顺序，索引、UV、图集矩形和色调来自 `plan.surfaces.items.Get(i)`。其中的绑定姿态坐标不会随 GPU 计算更新。
- 只读使用准备好的计划和设备字段。单次计划最多 4096 实例、1024 骨骼、65536 顶点，实例数与骨骼数的乘积最多 524288，与顶点数的乘积最多 2097152。重置、追加、报错或关闭会使上次结果失效。只在成功调度后读取 `device.completed` 个实例。
- GPU 负责顶点蒙皮。动画时间线、层级矩阵求解仍在 CPU，纹理采样、三角形绘制和混合交由调用方。同步读回与上下文切换有固定成本，小批次不保证更快。此入口不改变现有软件渲染或编辑器默认行为。

## 验证

仓库根目录用 Windows x64 的 `pwsh 7.7+` 串行执行。三个[单元测试](../tests/spine_gpu.test.wang) 不需要 GPU，覆盖局部数据打包、非法输入、旋转与负缩放。[原生基准](../src/tools/spine_gpu_bench.wang) 通过[业务模块工厂](business-modules.md) 按需创建真实 GPU 上下文，并验证关闭会话后设备和适配器均不可用。

```powershell
$ErrorActionPreference = 'Stop'
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','tests/spine_gpu.test.wang','-j','1') 120
Invoke-BeProcess $wang @('test','tests/spine_gpu.test.wang','-j','1','--native') 300
$run = New-BeRunCache
try {
    $bin = Join-Path $run.FullName 'bin'
    Invoke-BeProcess $wang @('build-bin','src/tools/spine_gpu_bench.wang','--backend','native','--no-plugins','-o',$bin) 300
    Invoke-BeProcess "$bin/blackengine.exe" @() 60
} finally { Close-BeRunCache $run }
```

基准输出硬件渲染器名称，用三个动画时间点依次提交 256、3、256 个实例，每个实例 10 个顶点。计算结果与 CPU 的 `spine.surfaces` 逐坐标对比，绝对误差必须小于 `0.000001`。另计时 32 批、8192 实例、81920 个顶点，耗时包含姿态打包、上传、调度和同步读回，不含初始化和对照计算。

本机 Windows x64 上，解释器和原生单元测试均为 3/3 通过。直接打开设备时，NVIDIA GeForce RTX 2080 SUPER/PCIe/SSE2 完成上述三组 CPU/GPU 对照，32 批实测共 11 ms。这是一次合成数据实测，不代表项目整帧性能。
