# BlackEngine VFX

纯 Wang 的固定 tick 粒子模拟。项目可在 `wang.toml` 的 `[dependencies]` 中加入指向此目录的 `vfx = { path = "../BlackEngine/packages/vfx" }`，再用 `import vfx;`。八个 `Vfx*` 函数和 VFX1 快照格式不变，见[模拟与绘制协议](../../docs/vfx.md)。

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
