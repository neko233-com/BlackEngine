# VfxHelper：确定性粒子与表现空间

在实际游戏中使用请先看 [各端 Player 粒子配置、检查器与验证](player-particles.md)。下文介绍底层 API 和独立演示。

[唯一实现](../packages/vfx/src/Vfx.wang) 位于 `packages/vfx/src/Vfx.wang`。外部项目可在 wang.toml 的 `[dependencies]` 声明 `vfx = { path = "../BlackEngine/packages/vfx" }` 后 `import vfx;`。框架项目直接使用 fw 入口，不同时加载镜像。经典 `particles/Sim.wang` 仍是浮点可变 dt 模拟，不参与此协议。

**导入迁移**　`src/particles/Vfx.wang` 保留下列八个函数并直接转发，调用者使用类型推断时可保留旧路径。Wang 不允许通过 `pub import` 重导出类型。显式使用 `vfx.VfxHelper` 或 `vfx.VfxBurst` 的工程应改用上述包导入，引擎仓内也可直接相对导入唯一实现。复制源码时须保留相对目录，玩家和独立参考测试统一使用 [stage-vfx.ps1](../tools/stage-vfx.ps1)。

```wang
import vfx;
fn main() {
    let h = vfx.VfxNew(256, 233);
    AssertEq(vfx.VfxSubmit(h, 1, 1, 500, 1000, 0, 24, 32, 16763955), true);
    AssertEq(vfx.VfxStep(h, 4), true);
    let world = vfx.VfxDraw(h, 1000);
    vfx.VfxCanvas(h, true);
    let ui = vfx.VfxDraw(h, 1000);
    Io.Println(ToString(vfx.VfxHash(h)));
}
```

- `VfxNew(capacity, seed)`：容量 1..4096，种子 1..2147483646；非法返回 Capacity=0 的禁用对象。每个世界独立持有实例。字段 Tick、Active、Pending、Capacity、Seed、Canvas 仅供观察，禁止绕过 API 修改。
- `VfxSubmit(h,tick,seq,x,y,z,count,life,rgb)`：全为 int64。坐标为 1/1000 单位，绝对值不超过 10⁹。tick 属于未来 64 步且 ≤10⁸；seq 为当步内全局稳定 ID（1..10⁸），重复键、迟到、超出窗口或超过 512 个待提交事件返回 false。count 1..4096、life 1..3600 tick、rgb 0..16777215。
- `VfxStep(h,ticks)` 推进 0..4096 步，总 tick ≤10⁸。先过期再按 (tick,seq) 排序接纳，满池时从后截断。每一批按整数种子展开速度，离散抛物线 y(t)=y0+vy·t−2t(t+1)；活动批次只保存出生点、颜色、存活时间和数量，不逐步积分浮点。调用方负责在推进前收齐该步权威事件。收到了迟到事件则恢复上一个正确快照、补全事件并重放，不能直接用网络到达顺序当 seq。
- `VfxHash(h)` 是已提交模拟状态的校验值，不含尚未到时的命令、插值和空间偏好；不是认证码。相同版本、种子、容量、事件序列及目标 tick 应同值。
- `VfxSnapshot(h)` 返回独立 List<int64>：魔数 1447450673（VFX1）、容量、种子、tick、命令链、按键排序的 8 元组（参数同 Submit，存活粒子 count 已裁剪）、末尾校验值。最大 36870 个元素。只传给同协议、容量、种子的 `VfxRestore(h,data)`。校验失败不修改世界，成功也不更改本地 Canvas。网络来源需业务层自行鉴权。
- `VfxDraw(h,alpha)` 不推进模拟，alpha 为前帧 0 到当前帧 1000 的定点插值因子，越界返回空列表。每个粒子输出七个 float64：`[space,x,y,z,diameter,rgb24,opacity]`。默认 0 为世界 3D，Y 向上，接摄像机朝向四边形批次；勾选 Canvas 时调用 `VfxCanvas(h,true)`，space=1，X/Y 是相对调用方锚点的局部像素，Y 向下，100 px/单位，Z=0，直径换算为像素。关闭时 false。此 API 只生成绘制流，渲染器负责相机、锚点、排序、材质与 GPU 提交，不会自动显示。按需调用以避免无用的列表分配。

在根目录复验模拟和玩家暂存。

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
foreach ($entry in 'tests/Vfx.test.wang','tests/PlayerEmitter.test.wang') {
    Invoke-BeProcess $wang @('check',$entry,'--ownership') 60
    Invoke-BeProcess $wang @('test',$entry,'--strict','-j','1') 75
    Invoke-BeProcess $wang @('test',$entry,'--strict','--native','-j','1') 75
}
pwsh -NoProfile -File ./tools/test-stage-vfx.ps1
```

macOS 上的严格 VM 和 native 分别通过 Vfx 4 项、PlayerEmitter 6 项。乱序、截断、快照回放与单步或批量到达 tick 13 都得到 2010254607。新增用例核对压缩后的八字段、挂起事件、对象身份和快照恢复，未测网络传输或终端显示。

`build-lib --target server` 目前可转换 19 个方法中的 18 个。按序提交使用 `List.Insert`。过期时仍用 `List.Swap` 保持存活对象身份和线性复杂度，该操作只可用于 AOT。严格所有权拒绝把 `Pop()` 或 `Get()` 的借用引用再存入容器。完整 WBC 发布未通过。

## 从绘制流到屏幕

同级工程还可在 `[dependencies]` 声明 `fx = { path = "../BlackEngine/packages/vfx-render" }`，用 `import fx;` 接收同一绘制流。无窗口依赖，直接消费列表，不需要改模拟或快照。完整示例在 [原生窗口](../tests/vfx-render/demo/src/main.wang) 和 [WGL 提交](../tests/vfx-render/demo/src/Wgl.wang)。

```wang
let view = fx.VfxView(1280, 720);
view.camera.position.z = 5.0;
view.anchor_x = 640;
view.anchor_y = 440;
// 每帧重用 view，按需调用 vfx.VfxCanvas(h, true) 切换。
if (fx.VfxPrepare(view, vfx.VfxDraw(h, 750))) {
    var i:int32 = 0;
    while (i < view.count) {
        let q = fx.VfxQuad(view, i);
        // 此处向宿主提交 [left,right) × [top,bottom)，q.rgb，q.alpha (0..255)。
        i += 1;
    }
}
```

- 世界流使用引擎右手相机，按中心深度裁掉 near/far 外的粒子，用垂直视角和深度把直径投影成像素，最小 1 px；从远到近稳定排序。Canvas 流仅加锚点（默认中心），不再次翻转 Y 或换算单位，按原顺序绘制。多层按调用顺序提交。
- 宽高分别 1..16384，裁剪为视口内的半开矩形 `left,top,right,bottom`。视角 1..179°、0.001 ≤ near < far ≤ 10⁹，相机方向与上向量不能共线。每批最多 4096 个同空间粒子，坐标绝对值 ≤ 10⁹、直径 (0,16384]、颜色为 RGB24 整数、不透明度 [0,1]。空流成功清空；非法流返回 false，保留上次批次。四边形及内部列表按峰值复用，视为只读，不跨下次成功准备持有。
- 纯 Wang 参考绘制：`fx.VfxPaint(view, target, false)` 对同尺寸 `core/Image.wang` 的 Image 作 source-over，传 true 作饱和加色。返回包括重叠的绘制像素数，尺寸不符返回 −1。只写 RGB，不读写场景深度。示例为屏幕朝向纯色方片，没有纹理、实体遮挡、跨平台宿主自动接入或网络传输。

### 复验

```powershell
$env:WANG_EXE = (Resolve-Path ../wang/target/release/wang.exe).Path
pwsh -NoProfile -File tools/test-vfx-render.ps1 -Gpu
```

不加 `-Gpu` 只执行模拟 3 项及绘制 4 项，解释器与 native 均通过。加开关需要当前主机的 wang-gui 原生 OpenGL 宿主与可用显示（Windows 桌面 / macOS / Linux X11）。脚本原生编译，在独立的 `build/vfx-render/<id>/` 写入 draw.log、result.json、BMP 和 PNG。直接运行该目录的 VfxDemo（Windows 为 VfxDemo.exe）以 60 Hz 固定步演示，C 切换空间，A 切换混合，R 重放，Esc 退出。

本机 RTX 5070 Ti：种子 233，tick 9 含待触发事件的快照推进到 24，模拟哈希 198589997。世界与 Canvas 分别提交 1300 / 1390 个方片，每隔 4 像素采样，非背景点分别为 7693 / 2802。恢复后逐步重放 15 次，两种空间读回 BMP 的 SHA-256 分别与各自首帧相同（前缀 C1420705、16D0B17D）；加色帧 9C83FCDC，与普通 Canvas 不同。tick 33 画面变化，tick 133 归零；逐字节校验全部帧裁剪区外与空帧一致。只比较同次运行的读回，不承诺不同驱动之间像素一致。
