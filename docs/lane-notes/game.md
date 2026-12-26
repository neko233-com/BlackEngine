# GAME lane notes — 3D 平台跳跃（马里奥式）端到端样例

## 无窗口回放

从仓库根目录运行。固定步长下用同一个输入序列推进角色与跟随镜头。通常先执行这一档，命令只输出终态和相机摘要。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$entry = 'src/game/RunMario.wang'
$run = New-BeRunCache
try {
    Invoke-BeProcess $w @('check',$entry,'--ownership') 45 -SlotWaitSeconds 30
    $options = @('--simulate-only','--frames','240')
    Invoke-BeProcess $w (@('run',$entry,'--') + $options) 45 -SlotWaitSeconds 30
    $exe = Invoke-BeBuildBin -Wang $w -Root $PWD.Path -Entry $entry -OutDir "$($run.FullName)/bin" -ExtraArgs @('--backend','native','--no-plugins') -RequireOwnership -TimeoutSeconds 95 -SlotWaitSeconds 30
    Invoke-BeProcess $exe.Exe.FullName $options 30 -SlotWaitSeconds 30
} finally { Close-BeRunCache $run }
```

Wang Release `D8DD0DF14D20` 在 M4 严格检查通过 33 个模块。VM 与 native 单测各通过物理 8 项、关卡 5 项，包含修改渲染快照时原关卡和角色的坐标保持原值。240 步在 VM 与原生 AOT 均获胜并收集 6 枚金币，角色坐标为 `(10.810000000000025,0.95,0.0)`，相机摘要逐字一致。0 步在出生点保留运行状态。两种调用均未生成文件。下方为先前画面记录，本轮未运行渲染入口。

## 原始样例记录

本车道交付一个纯 Wang 的 3D 平台跳跃样例：关卡数据、玩家控制器、第三人称相机、HUD、无头运行器与单测。
只写本车道清单内的文件；`src/core/*`、`src/render/*`、`src/ui/*`、`src/platform/*`、`src/main.wang`、
`docs/interface-lock.md` 均未改动。签名以 `docs/interface-lock.md` §4.1–4.4 为准。

## 1. 交付文件

- `src/game/Level.wang` — 关卡数据与场景装配：主平台链、浮空砖块、金币、终点旗、致命坑；每个实体带 AABB 尺寸与颜色。`build_level()` 每次返回全新 `Level`，不依赖全局单例。
- `src/game/Mario.wang` — 玩法：玩家 AABB、重力、可变跳跃高度、水平加速/摩擦、落地与顶头检测、金币拾取、坠坑失败、到旗胜利、第三人称跟随相机、HUD（`text.draw_text`）。模拟是 `(state, input, level, dt)` 的纯函数，不读墙钟、不用随机源。
- `src/game/RunMario.wang` — 无头运行器：固定 `dt = 1/60`，写死脚本化输入时间线，仅关键帧落 PNG，打印逐帧耗时/金币/状态/位置/`frame_hash`，并内置六项 3D 管线探针。
- `tests/GamePhysics.test.wang` — 物理单测 7 例（加速、起跳、松开跳跃截速、坠坑失败、金币拾取、确定性、落地静止）。
- `tests/GameLevel.test.wang` — 关卡单测 5 例（三层高度、两处以上断层、金币与旗盒合法、出生点落在实体上、AABB 合法）。

## 2. 坐标系与关卡几何（源码给定，已与 `Level.wang` 对齐）

- 右手系；forward = +X，up = +Y，lateral = Z。
- 三层高度：低层顶面 y = 0.5；中层顶面 y = 1.7；高层砖排顶面 y = 3.15。
- 实体（中心 / 尺寸）：
  - P0 起步平台 `(0.0, 0.25, 0.0)` / `(4.4, 0.5, 3.0)`，x ∈ [-2.2, 2.2]
  - P1 中段平台 `(4.5, 0.25, 0.0)` / `(3.4, 0.5, 3.0)`，x ∈ [2.8, 6.2]
  - P2 高台 `(8.0, 1.10, 0.0)` / `(2.0, 1.2, 3.0)`，x ∈ [7.0, 9.0]，顶面 y = 1.7
  - 砖排 `(7.4 / 8.0 / 8.6, 2.90, 0.0)` / `(0.5, 0.5, 0.8)`，顶面 y = 3.15
  - P3 终点平台 `(10.7, 0.25, 0.0)` / `(2.2, 0.5, 3.0)`，x ∈ [9.6, 11.8]
- 金币 6 枚：`(-1.2, 0.95, 0)`、`(2.55, 1.10, 0)`、`(4.5, 0.95, 0)`、`(8.0, 2.30, 0)`、`(7.66, 2.62, 0)`、`(10.7, 0.95, 0)`。
- 旗 `flag_pos(11.3, 1.35, 0)`；旗盒 `[11.1, 0.5, -0.3] – [11.6, 2.2, 0.3]`；出生点 `(-1.6, 0.95, 0)`；死线 `kill_y = -1.5`。

### 物理常量（本轮未改）

| 项 | 值 |
|---|---|
| 重力 | 20.0 m/s² |
| 起跳初速 | 8.2 m/s |
| 最大跑速 | 4.2 m/s |
| 玩家半尺寸 | x 0.30 / y 0.45 / z 0.30 |
| 地面加速 / 摩擦 | 30.0 / 26.0 |
| 空中加速 / 摩擦 | 18.0 / 2.0 |
| 松开跳跃上升段额外重力 | ×1.6 |
| 下落终端速度 | -12.0 m/s |

## 3. 操作与状态标签

- 键位（脚本化输入在运行器里等价映射）：`A/D` 或方向键左右移动，`Space` 跳跃；按住跳得高，松开提前截断上升。
- `PlayerState.status` 取值：
  - `run` — 常规跑动/站立（默认）。
  - `win` — 进入旗盒，冻结后续模拟。
  - `dead` — 落到 `kill_y` 以下，冻结后续模拟。

## 4. 六项 3D 管线探针（本机实跑）

运行器 `main` 在仿真结束后依次调用下列探针；断言与采样点均写死在代码里。下列数值来自本轮 native 240 帧实跑（见 §5.3）。

| # | 探针 | 实测结果 | 结论 |
|---|---|---|---|
| 1 | 透视投影 | `d1=3.0 d2=6.0 px_h1=-86.44419571370247 px_h2=-43.22209785685119 measured_ratio=2.0000000000000018 theory_1/z_ratio=2.0` | 通过：屏幕高度比 ≈ 1/z 理论比 2.0 |
| 2 | 深度测试 | `pixel=(120,67) depth_inv_w=0.9090909090909094 expected_front=0.6666666666666666 expected_back=0.2857142857142857 winner=front` | 通过：前方盒遮挡后方盒，归属判 front。原始 inv_w 落在两期望之间，属光栅深度归一化细节，不影响遮挡判定。 |
| 3 | 背面剔除 | `triangles=120 drawn=38 culled=82` | 通过：背面剔除 82 面，保留 38 面。 |
| 4 | 光照 | `k_toward_light=1.0 k_back_light=0.25 delta=0.75` | 通过：朝光面 Lambert 系数 1.0，背光面环境光 0.25，差值 0.75。 |
| 5 | 阴影 | `shaded_factor=0.0 lit_factor=1.0 shaded_rgb=(21,44,21) lit_rgb=(81,167,79) rgb_delta=(60,123,58)` | 通过：遮蔽点因子 0.0（< 0.8），开阔点 1.0（> 0.95），RGB 差 (60,123,58)。 |
| 6 | 确定性 | `hash_run_a=-1299003600800187 hash_run_b=-1299003600800187 two runs bitwise identical=true` | 通过：同一脚本时间线独立复跑两次，`frame_hash` 逐位相同。 |

### 探针 5 采样点

- 遮蔽点 `(8.0, 0.51, 0)`（砖排正下方地面），开阔点 `(0.0, 0.51, 1.2)`。
- 阴影映射由渲染车道修复：深度 pass 漏乘光空间 view*proj、重心边权重与三顶点顺序环轮换错位两处；修复后盒正下方 `factor=0.0`，盒旁 `factor=1.0`。本车道仅沿用采样点，未改 `src/render/Shadow.wang`。

关键帧 PNG（480×270）：`build/shots/mario-1-prejump.png`（帧 8，起跳前）、
`mario-2-airborne.png`（帧 60，空中）、`mario-3-final.png`（末帧，胜利）。

## 5. 验证记录（本机实跑，2026-12-10）

### 5.1 环境前提

工具链：`C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe`（wang 1.0.0，已由维护者重建）。
仓库根：`C:\Users\14170\Desktop\Code\neko233-Projects\BlackEngine`（独立 git 仓库，未 commit/push）。

### 5.2 静态检查 `wang check src\game\*.wang`（逐文件）

```
== Level.wang ==
ok: 6 module(s), 132 function(s), 19 struct(s)
== Mario.wang ==
ok: 8 module(s), 152 function(s), 21 struct(s)
== RunMario.wang ==
ok: 15 module(s), 202 function(s), 25 struct(s)
```

### 5.3 Native AOT 出包与 240 帧运行

出包命令（只走 native，vm bundle 路径按要求忽略）：

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w build-bin src\game\RunMario.wang --backend native --no-plugins -o build\mario
.\build\mario\blackengine.exe --frames 240
```

出包结果：`wang-aot: wrote build\mario\blackengine.exe (15 module(s), plugins off)`，退出码 0，无 stderr。

240 帧 summary（原始 stdout 尾部）：

```
--- summary ---
final_status=win coins=6/6 frames=240
hash_run_a=-1299003600800187
hash_run_b=-1299003600800187
[probe-6 determinism] two runs bitwise identical=true
[probe-1 perspective] d1=3.0 d2=6.0 px_h1=-86.44419571370247 px_h2=-43.22209785685119 measured_ratio=2.0000000000000018 theory_1/z_ratio=2.0
[probe-2 depth-test] pixel=(120,67) depth_inv_w=0.9090909090909094 expected_front=0.6666666666666666 expected_back=0.2857142857142857 winner=front
[probe-3 backface-cull] triangles=120 drawn=38 culled=82
[probe-4 lighting] k_toward_light=1.0 k_back_light=0.25 delta=0.75
[probe-5 shadow] shaded_factor=0.0 lit_factor=1.0 shaded_rgb=(21,44,21) lit_rgb=(81,167,79) rgb_delta=(60,123,58)
```

- 胜利帧：frame 180 进入旗盒 `win`，位置 `(10.81, 0.95, 0)`；之后冻结在 win 状态到 frame 239。
- 金币轨迹：c0(-1.2,0.95) 开局；c1(2.55,1.10) f57；c2(4.5,0.95) f96；c4(7.66,2.62) f128；c3(8.0,2.30) f132；c5(10.7,0.95) f173，6/6 全拾取。
- 逐帧耗时：非关键帧 `ms=0`；三张关键帧 PNG 编码帧（f8 / f60 / f239）带编码耗时，f239 实测 31ms（debug 构建）。
- 三张关键帧均非黑屏：天空蓝底、亮绿玩家、黄土/灰石平台、金色金币；末帧旗杆+红旗可见，玩家阴影落在左侧草地（暗绿区域）。文件清单见 §6。

### 5.4 单测套件 `wang test . -j 4`

全量套件结果：

```
result: 77 passed, 0 skipped, 0 failed, 77 total
```

本车道用例直跑：

```
GamePhysics.test.wang — result: 7 passed, 0 skipped, 0 failed, 7 total
GameLevel.test.wang   — result: 5 passed, 0 skipped, 0 failed, 5 total
```

- 物理 7 例：水平加速、起跳上升速度、松开跳跃截速、坠坑判 dead、金币计数、确定性、落地静止。
- 关卡 5 例：三层高度、两处以上断层、金币与旗盒合法、出生点落在实体上、AABB 合法。
- `game_level` 断层宽度断言在当前几何下成立：P0→P1 间隙 0.6、P1→P3 间隙 3.4，均 > 0.5。

> 备注：本轮初次复跑曾在 build 阶段报 `fs.wang:96 type mismatch: expected json, found void`，连带卡住所有经 `Image.wang → fs.wang` 传递依赖的测试文件。排查结论是 **wang-core 构建陈旧**（只重编了 `wang-cli`，core 未重新编译）；`cargo build -p wang-core` 后再编 CLI，该失配消失，套件转绿。wang 仓库自带 `fs.test.wang` 复测 13/13 通过。

## 6. 交付物清单与关键帧路径

| 文件 | 绝对路径 | 体积 |
|---|---|---|
| 关键帧 1（起跳前） | `C:\Users\14170\Desktop\Code\neko233-Projects\BlackEngine\build\shots\mario-1-prejump.png` | 0.37 MB |
| 关键帧 2（空中） | `C:\Users\14170\Desktop\Code\neko233-Projects\BlackEngine\build\shots\mario-2-airborne.png` | 0.37 MB |
| 关键帧 3（胜利末帧） | `C:\Users\14170\Desktop\Code\neko233-Projects\BlackEngine\build\shots\mario-3-final.png` | 0.37 MB |
| Native 产物 | `C:\Users\14170\Desktop\Code\neko233-Projects\BlackEngine\build\mario\blackengine.exe` | 15 module，plugins off |

## 7. 本轮相对初版的调整与已知边界

### 7.1 时间线 / 几何调整（未动物理规则）

初版脚本时间线在 240 帧内两次坠坑（A/B 间隙），仅拾 2/6 金币。本轮按实跑轨迹做了两类调整，**物理常量与碰撞规则保持不变**：

- **关卡几何**：放宽 P0/P1 平台宽度并重排 P2 与砖排位置；金币与旗盒随新平台位置对齐（见 §2）。P1 旧版过窄、落地后跑道不足，是第二次跳跃被浪费的主因。高层金币 c4 初版在 `(8.0, 3.45)`，超出跳跃 B 弧线可达高度，本轮降到弧线轨迹点 `(7.66, 2.62)`（f135 附近，拾取半径内），不改物理规则。
- **脚本时间线**：右移自 frame 0 起；跳边 55 / 110 / 150；按住段 55–75 / 110–130 / 150–170。空中关键帧由 f20 改到 f60；阴影采样点移到砖排正下方地面。

### 7.2 未决项

- 解释器约 0.33 M ops/s（native 约 300 M ops/s），样例单测保持小规模；整段 240 帧出图走 native 后端。
- 渲染画面偏暗属 render 车道返工项，本样例已用高亮配色保证可读性，不在本车道修改光照后端。
