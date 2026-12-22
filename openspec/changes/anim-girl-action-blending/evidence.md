# 动作、合批与原生渲染验收

2026-12-23，macOS Apple M4。以下命令从引擎根目录按改动选择，模板放在同级目录，素材仅使用本机副本。新引擎模块的 API 及资源释放要求见 [接口约定](../../../docs/interface-lock.md#2026-12-23-桌面绘制相机与水体)。

## 无窗口

```powershell
pwsh -NoProfile -File ./tools/be.ps1 test InstanceGL:exact_extension_match
$entry='../BlackEngine-template-AnimGirl/run.ps1'
pwsh -NoProfile -File $entry -Mode poses
pwsh -NoProfile -File $entry -Mode walk
pwsh -NoProfile -File $entry -Mode encounter
pwsh -NoProfile -File $entry -Mode water
pwsh -NoProfile -File $entry -Mode build
```

- 引擎 DrawBatches 4、InstanceGL 1、SkyboxGL 2、NativeCameraStack 2、Water 5 项 VM/native 通过。DrawBatchesProbe 验证 150 个静态输入合为 30 组、256 个外部连续区段合为一组、64 个打包区段合为一组，8192 字节一致。CPU 计划基线两轮 153、147 ms，合批 133、135 ms，每轮 10000 次。
- 模板增量 VM/native 覆盖 Actions、Direction、Hud、Stack、Studio、Walk 和 Surface，原生主程序通过所有权检查。动作中断保留姿态和速度，520 tick 内指尖纵向行程 0.806 m，单步最大纵移 0.0535 m。支撑脚矩阵不因上半身手势改变。真实骨架连续走、快走和转向 180 tick 有 12 次着水，支撑鞋底最大高度误差 6.53 mm。手套在近景演出第 6.95 秒仍可选中。
- 站姿缓存采用 120 Hz 加局部细分，测试区间中点的最大矩阵分量误差 0.029，非角度或米数。最近一次 360 次完整动作采样从直接曲线 152.747 ms 降至缓存 46.022 ms，不含初次缓存建立。此项针对一个角色的固定呼吸片段。
- WaterReplay 17² 网格 240 tick 哈希 2058423429。96² 波场 480 tick 全量打包 17694720 字节，脏区打包 15097208 字节，哈希均为 2062050396。全量两次用时 144/146 ms，增量 130/149 ms。脏区减少数据量，CPU 耗时没有稳定下降。

## 实机

```powershell
pwsh -NoProfile -File ../BlackEngine-template-AnimGirl/run.ps1 -Mode verify -Language zh-CN
pwsh -NoProfile -File ../BlackEngine-template-AnimGirl/run.ps1 -Mode readback
```

- 1920×1080 客户区。图形设备报告 GL_ARB_draw_instanced。五人共用网格、皮肤贴图、控制和布料，单独采样错相骨骼，角色各通道逐个绘制 380 次，改用 GPU 实例化后 76 次，像素 CRC 均为 2623659874。32 个动态水花四边形合为一批。1024² RGBA16F 六面天空盒在转镜和演出期间重建 0 次。水面每帧采样当前和前一 tick 的高度场。
- 两种五人提交都使用同一批次顺序和打包矩阵。每组预热 24 帧、采样 120 帧，抓图不计时。姿态缓存逐个绘制与实例化的提交 P50 为 6.777/6.110 ms，P95 为 7.901/7.501 ms，整帧 P95 为 10.659/10.880 ms。present 等待 P95 从 3.443 升至 4.330 ms。不能据绘制调用数推断刷新率提升。
- HUD 在后处理后独立叠加，图集与动态区段将 64 个元素合为一次绘制。优化前 HUD 场景提交 P95 为 4.622 ms，独立 `-Mode overlay` 复验为 3.927 ms。折叠、展开、招手、敬礼和鞠躬重新读回，HUD 帧 CRC 3601509722。输入为程序触发，未测物理键鼠或长时间运行。
- 仅 AnimGirl 桌面 GL 入口接入并实测。其他玩家、编辑器、平台和大规模异构场景未验证。
