# BlackEngine VFX

纯 Wang 的固定 tick 粒子模拟。本包保留唯一 `src/Vfx.wang` 实现；新源码按 Wang1.0.11 使用大驼峰导入别名。独立命名安装实际已通过，旧相对路径示例仅历史背景。八个 `Vfx*` 函数和 VFX1 快照格式不变，见[模拟与绘制协议](../../docs/vfx.md)。

## 从 Bursts 迁移

直接读过 `VfxHelper.Bursts` 的代码需要迁移并重新编译。使用 `BurstCount() -> int32` 取得存活与待发批次总数，使用 `BurstIndex(i: int32) -> int32` 取得当前第 i 批的物理槽号。越界返回 -1。下面的遍历按 `(Tick, Seq)` 获取已发出的批次。

```wang
const n = h.BurstCount();
var i: int32 = 0;
while (i < n) {
    const burst = h.Slots.Get(h.BurstIndex(i));
    if (burst.Tick > h.Tick) { break; }
    Io.Println(burst.Count);
    i += 1;
}
```

- 仅通过 `VfxSubmit`、`VfxStep`、`VfxRestore` 改变批次。提交、推进、恢复后重新查询索引。槽号会复用，跨 tick 识别批次用 `(Tick, Seq)`。
- `Slots.Len()` 含空闲槽，最大为容量加 512。每步线性压缩有效整数索引，把回收索引留在尾部；只在接收新命令时用新对象占槽，已持有的退役对象不被改写。首次生效时存活对象的 `Count` 可能按容量裁剪。
- 快照只序列化有序有效前缀，忽略空闲槽。恢复成功后重建槽表，恢复失败时原状态保持不变。

## 无窗口验证

从仓库根目录运行[复用示例](examples/BurstSlots.wang)。容量为 2 时，100 tick 内最多占用四个槽，同时验证旧引用、快照与绘制流。macOS 本机的源码 VM 与嵌入式 WBC 均返回 `1598996709`。

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
$entry = "packages/vfx/examples/BurstSlots.wang"
$run = New-BeRunCache
try {
    Invoke-BeProcess $wang @("check",$entry,"--ownership") 30
    Invoke-BeProcess $wang @("run",$entry) 30
    Invoke-BeProcess $wang @("build-bin",$entry,"--backend","vm","--no-plugins","-o","$($run.FullName)/bin") 60
    $name = if ($IsWindows) { "blackengine_vfx.exe" } else { "blackengine_vfx" }
    Invoke-BeProcess "$($run.FullName)/bin/$name" @() 30
} finally { Close-BeRunCache $run }
```

本机 release 编译器下 `build-lib packages/vfx --target server` 完整编入 21 个方法。项目级 [VFXGraph](../BlackEngine-VFXGraph/README.md) 还依赖额外的 JSON 模块，需独立验证。原生三包调用可用 `pwsh -NoProfile -File tools/test-stage-vfx.ps1` 复验，42 粒子的哈希为 `1153008816`。

## 当前纯固定 tick 源码验收 / Current pure fixed-tick scope

官方 Wang1.0.11 CWANG=0、BlackEngine >=0.5.0。Mac ARM64 strict 根21函数/1模块与原 `examples/BurstSlots.wang` 22/2 诊断为零。唯一正式语义 import preview/apply 将例子局部 `vfx` 改为 `VfxModel`，原100 tick（容量2最多4槽）全部断言、退役引用、快照恢复、模拟 packed draw 数据及原 hash 1598996709 均保留；实际原入口 Source 输出1598996709。仅在隔离 scratch 将原函数声明 `fn main()` 改为 `@Test fn BurstSlots()`，原同一完整函数体各 Source/WBC/native 通过1项，实际凭证 `07e9ad926c98ad1e1d75d871034ddd84037f9955c2f53d54fec9da8cc1dd24db`。私有测试适配不重复发布，`src/Vfx.wang` 和唯一源实现完全未改。独立 Linux x64 命名 `GameVfx` branch-installed strict22/2 及另一个小型重复提交拒绝、容量、恢复与到期 Source marker 实际通过（[run52871989589](https://github.com/neko233-com/BlackEngine/actions/runs/52871989589)，v3 lock `7d6a32e738fa7c82c9875ffaae8308b8cfd42804ecb3446d2450d2670fa3e941`）；同一准确源码 [vfx-fixed-tick-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/vfx-fixed-tick-v0.1.0) 不可变独立冻结，非另一次 tag 运行。无渲染器、GPU、画面、设备、吞吐、FPS 或实际绘制声明。
