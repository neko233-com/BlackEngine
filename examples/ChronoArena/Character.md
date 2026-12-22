# Demo3D 角色实测

在仓根使用 PowerShell 7.7+。需要 macOS 图形桌面、Wang release 和 [锁定的 GUI](README.md)。本机已在 `build/UnityChan-Art` 生成资源目录，无需重新提取。其他工作区请先按[美术导入](../../docs/portable-art.md)将自己有使用权的 UnityChan 1.4.0 包暂存到同一位置。素材、角色截图和游戏包不随源码分发。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode demo3d-character
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode demo3d-character-proof
```

第一条使用实际 OrbitPlayer，WASD 移动，Q/E 转向，J 拾取，R 重置。默认演示期限 600 秒，可用 `-Seconds` 调整。第二条先在相同入口开启角色模式，自动运行 20 帧，再启动独立回放。未启用角色时原 `-Mode demo3d` 仍使用原来的信使。未人工游玩或测量实体按键。

## 运行路径

- [资源映射](src/CharacterArt.wang)按本地报告选取模型、RUN00_F、WAIT00 和贴图。受管运行目录只接收本机暂存的 FBX、PNG、清单和原有背景。逐个核对用到的文件摘要。忽略源文件中的绝对贴图路径和 Unity 脚本。
- [FBX](../../packages/asset-library/src/Fbx.wang)读取二进制 7400。解码器容量和合计预算见[接口约定](../../docs/interface-lock.md#2026-12-22-原生-fbx-角色)，前置导入工具仍有独立限制。模型和两段动作直接读取本地源文件，未写入 WAL1，未验证独立发行包。
- [网格](../../packages/asset-library/src/FbxMesh.wang)按几何 ID 和原控制点匹配蒙皮，保留 UV 接缝，解析首套 UV 和法线。当前三角扇拆分适用于凸面。未验证多实例几何或任意凹多边形。
- [骨骼](../../packages/asset-library/src/FbxRig.wang)处理层级、绑定矩阵、稳定选取的四个权重及刚性附着。15 个网格有蒙皮，8 个使用模型节点变换。两个动作共享 223 个矩阵槽。跳过时间零之前的绑定帧，动画由固定步长和插值驱动，位移仍由原玩法决定。起停按实际步幅混合局部平移、缩放和欧拉角短弧，之后组合父变换。只验同一骨架的单层烘焙曲线，未接入表情形变、多层动画和非零旋转枢轴。
- [原生绘制](src/SkinnedDraw.wang)使用 GPU 顶点蒙皮、局部矩阵表和相同姿态的平面硬阴影。23 个分组、16056 个三角形、9 个材质槽、12 张纹理。按 FBX 贴图名绑定漫反射，按该角色的命名规则关联头发和服装的法线与高光。眼部和脸颊单独混合。使用自有[着色器](src/CharacterShader.wang)，未加载 Unity Shader、控制器或 Prefab。
- 近景使用较低的栏杆和偏轴构图。可能挡住角色的水晶保留地面提示。后处理在高亮区限制泛光，贴图使用 mipmap，避免眼睛、头发和服装高频细节在缩小时闪烁。未验证动态自阴影或与原版 Unity 逐像素一致。

## Apple M4 实测

macOS 原生 OpenGL，Wang release SHA-256 `943d82d7744143851e3c26a5baf4408d2ba62db00bf37a1e99c047d45539567f`，wang-gui v0.4.0。严格检查通过，OrbitPlayer 50 个模块，CharacterProof 52 个模块。常规入口角色模式 20 帧、20 tick。独立回放用固定输入前后移动和转向。每档预热 30 帧，统计 120 帧。间隔从一次 present 返回量到下次返回，含事件读取、CPU 工作、驱动与窗口等待。抓图在计时段之前。

| 原生缓冲 | P50 ms | P95 ms | P99 ms | 最长 ms | 超 16.67 ms | 超 8.33 ms |
|---|---:|---:|---:|---:|---:|---:|
| 1280×720 | 11.203 | 14.241 | 16.660 | 25.374 | 1/120 | 120/120 |
| 3840×2160 | 11.363 | 13.789 | 14.135 | 24.749 | 1/120 | 120/120 |

| P95 ms | 动画采样 | 庭院 | 角色提交 | 后处理与 HUD | CPU present |
|---|---:|---:|---:|---:|---:|
| HD | 0.222 | 2.109 | 1.674 | 4.871 | 5.602 |
| 4K | 0.247 | 2.259 | 1.925 | 4.546 | 5.264 |

分项分位数不能相加。两档最长 CPU present 分别为 16.529 / 16.446 ms。没有 GPU 完成时间、实际显示间隔、持续 60 或 120 Hz、物理输入延迟结论。4K 为实际窗口缓冲读回，未改变显示模式。Windows、Linux、移动和 Web 未验证。

单独的 HD 前后对照各 120 帧。把批次内的 OpenGL 符号查询移到渲染器创建时，角色提交 P95 从 12.053 降至 1.722 ms，整帧 P95 从 24.572 降至 13.987 ms，三张读回 CRC 不变。表中为随后接入过渡动画后的独立采样。

### 画面证据

`examples/ChronoArena/build/actor-{1280,3840}-{portrait,idle,run}.png` 是原生帧缓冲结果。另存 `actor-3840-detail.png`，为 4K 同一帧中央区域 984×924 原像素读回。特写用专门机位且不画 HUD，跑步和待机保留游戏界面。保持机位、场景和 HUD 不变，仅切换 0.31 / 0.52 秒跑步采样，统计红通道差值绝对值大于 20 的像素。

| 尺寸 | 特写 CRC32 | 待机 CRC32 | 跑步 CRC32 | 下一姿势 CRC32 | 变化像素 |
|---|---:|---:|---:|---:|---:|
| HD | 1482915546 | 1470355896 | 3745578886 | 3995525198 | 30226 |
| 4K | 2996907628 | 83425513 | 2806985 | 2462261589 | 269606 |

## 复验边界

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
foreach ($module in 'Fbx','FbxMesh','FbxRig','Gzip') {
    $file = "packages/asset-library/tests/$module.test.wang"
    $suite = @('test',$file,'--strict','-j','1')
    Invoke-BeProcess $w $suite 60
    Invoke-BeProcess $w ($suite + '--native') 90
}
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode replay
```

四组 VM 和 native 各通过 3、3、6、5 项。原版 OrbitProof 1280×720 跑 84 帧，拾取 1 次、目标切换到 1。原战斗回放 480 tick，丢步 0，hash=28441775，trace=1367817846。通用 `src/render/Skin.wang` 的独立所有权问题见 [Rig](Rig.md)，该历史模块不在本次 FBX 路径中。
