# 单人角色和独立压测场景

- 主场景采用单套骨骼和单行姿态纹理。原先的数字 5、五人按钮、人数统计和实例化循环已撤出查看器。HUD 同一位置切换灯光。单人调试流程也不再切到性能场景。
- [CharacterCrowd](../../../packages/skinned-mesh/tests/CharacterCrowd/README.md) 由蒙皮模块单独持有多人着色器、测试、运行入口和输出目录。迁移后用 `pwsh -NoProfile -File ./packages/skinned-mesh/tests/CharacterCrowd/run.ps1 -Mode proof -Staged` 启动，依次实测 25、100 原始、100 远景、256 和 1024 人。历史性能见 [同屏测量](../desktop-crowd-frame-budget/evidence.md)。
- 模板 `-Mode face` 检查真实面部，颏部无裸边或非流形边，身体未挡住下巴。脸部按下颌局部曲线构造暖色细边。2048² Depth24 投影与画面共用当前骨骼、裙摆和前倾。刘海投影在眼睛与面颊区减弱，颈部保留较深阴影。方向由 J/K 调整，O 连续转动，L 切换预设。
- 主场景执行 `pwsh -NoProfile -File ../BlackEngine-template-AnimGirl/run.ps1 -Mode display -Language zh-CN`，实测 2× 时角色特写 CRC 1488517179，按 5 和从其他画质返回后 CRC 不变。同姿态开关阴影，脸颈区域绿色通道差值大于 3 的像素有 11687 个。只改主光方向，差值大于 8 的有 18570 个。仅此资产和 macOS Apple M4 已验证。
