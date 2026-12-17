# 技能训练场：从输入到 3D 玩家

这是一个可选的项目代码示例，不是 Editor 系统按钮或引擎内置玩法。使用同级 Framework233-BlackEngine 工作副本、固定的 Demo3D 子模块和 Wang release CLI。在 BlackEngine 根目录用 pwsh 7.5+ 运行，父目录要存在，目标项目必须不存在：

```powershell
$env:WANG_EXE=(Get-Item ../wang/target/release/wang.exe).FullName
$p=Join-Path $PWD 'build/SkillArena'
pwsh -NoProfile -File tools/new-skill-game.ps1 -Project $p
pwsh -NoProfile -File tools/templates.ps1 -Action Test -Project $p
pwsh -NoProfile -File tools/templates.ps1 -Action Play -Project $p -GraphicsBackend d3d12
```

生成器可传 `-FrameworkRoot` 和 `-ApplicationId`。只用可信的框架目录，因为安装会运行该目录的 tools/framework.ps1。编译检查通过后才发布到目标路径。编辑生成项目内的 src/gameplay.wang 和 vendor/Framework233-BlackEngine；不回写上游。默认打包 assets/main.scene，项目不安装业务工具栏。需要自定义按钮时走[项目 Editor 扩展](../AGENTS.md)，不要把示例写进模板。

## 试玩

- 出生点按住空格至角色浮起，再松开：向右冲刺 1.92。此时不会自动得分；再按一次拾取第一颗目标。按 R 重置。
- WASD 走动，Q/E 环绕。空格按下时尝试拾取，松开时触发动作：1–8 tick 小跳，9–23 tick 大跳，24 tick 起冲刺。跳跃只改变渲染高度，不改变地面拾取范围。
- 依次按 S、D、空格，首尾间隔不超过 30 tick：最后按下先尝试拾取，再向右突进 2.40。按住不叠加冲刺。冲刺和突进均受场地边缘限制。
- Android 左侧拖动、右侧按住或松开；[手柄逻辑映射](player-gamepads.md)用方向和南键。上述时长按模拟时钟计算：1 倍速每秒 60 tick。2 倍速下蓄力时间减半。

每个 Session 有独立 SkillPlayer、输入历史和姿态缓冲。bindings() 定义命令、优先级和 TimelineX 取消窗口。组合技的首个恢复 tick 禁止取消，以消费其松开事件。修改窗口时保留长按不重复冲刺测试。零步重绘不推进输入。R 清空动作、得分和输入历史。模板的旧软件回放只为 demo_3d 测试生成素材；不能代表 GPU 实际画面。

## 分层复验

以下步骤互相独立。Windows 的两次实装需串行。MuMu 默认实例 0。完整 Web 测试需要 Emscripten、Edge 硬件 WebGPU、Node 能解析 playwright-core；只需要 ABI 时可传 -AbiOnly。

```powershell
pwsh -NoProfile -File tools/test-skill-project.ps1
pwsh -NoProfile -File tools/windows/test-skill-game.ps1 -GraphicsBackend d3d12 -VerifyInstall
pwsh -NoProfile -File tools/windows/test-skill-game.ps1 -GraphicsBackend wgl -VerifyInstall
pwsh -NoProfile -File tools/android/verify-mumu-skills.ps1
pwsh -NoProfile -File web/test-skill-game.ps1
```

对同一组向量检查两个导出物。将 $web 替换为上一步输出的 **Skill game build and evidence** 目录，不是 player 子目录。iOS 探针在 Windows x64 MSVC 编译导出包中的 Wang C++ 单元，不会构建 Swift、Metal、签名或运行 iPhone。

```powershell
$web='build/web/skill-<id>'
$d=(New-Item -ItemType Directory -Path "build/skill-cross-$([guid]::NewGuid().ToString('N'))").FullName
node tools/skill-matrix.mjs generate "$d/cases.bin"
pwsh -NoProfile -File tools/ios/test-skill-matrix.ps1 -Cases "$d/cases.bin" -Trace "$d/native.bin"
node web/skill-matrix.mjs $web "$d/cases.bin" "$d/web.bin"
node tools/skill-matrix.mjs verify "$d/cases.bin" "$d/native.bin" "$d/web.bin"
```

131,072 个参数化场景 = 4 个倍率 × 8 个按住帧长 × 64 种按住移动/旋转组合 × 64 种松开移动/旋转组合。每例重置、按住、松开、再次拾取，对后三个阶段各取前 12 个 float32。独立公式检查视角、分数、闪光、目标数、主角姿态和首目标状态，容差 1e-5。失败信息包含从零开始的 id、输入四元组、阶段、槽位。按键顺序连招和多会话隔离另测。这些是共享 ABI 输入场景，不是 131,072 次装机、画面测试或全引擎覆盖率。

## 本轮实测

- 生成项目：17 项解释器、同组 17 项 native 通过，0 unsupported。另测已有项目拒绝写入、缺失依赖不发布。
- D3D12、WGL：RTX 5070 Ti，分别 MSI 实装、166 次读回、卸载临时产品。MuMu Android 15 x86_64 实装，按住 48 tick 松开 x=1.92，重按得分 1；触屏组合技 x=0.24 → 2.64。Edge 硬件 WebGPU 56 帧样本。未测实体手机和手柄。
- Windows EXE、APK、Web 和 iOS 源包分别读回的主场景 BE2 均为 2,861,580 B，SHA-256 `42C205ACB186228725AB184E451B988F54690A0987DB3A5184EB2AFA663C8E09`。同一模板内容，独立的测试应用身份。
- 矩阵两份轨迹各 18 MiB，131,072 例均通过，含 16,384 例冲刺、10,848 例拾取；本机比较最大差 0。错误数值、NaN、截断轨迹均拒绝。不能由此推断任意平台浮点确定性。
