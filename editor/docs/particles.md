# 粒子检查器

在 GPU gameplay 的 Demo2D / Demo3D 工程中打开 **Tools → Particle Inspector…（工具 → 粒子检查器…）**，也可搜索“粒子”或 `particle`。面板只编辑当前项目的 `assets/particles.json`，不会启动项目代码。缺少文件时显示默认值，**按保存才创建**。支持在 Asset Live 和已单独授权的 Code Live 期间编辑。常规 Play、双席或构建任务请先停止。

1. 勾选 **Enable particles / 启用粒子**。取消勾选并保存即可关闭发射，保留全部参数。
2. **Canvas**：3D 默认使用世界坐标，勾选后改为屏幕空间；2D 固定开启。世界空间 1000 对应 1 单位；Canvas 原点在中心，1000 对应 100 px，Y 轴向上。
3. 输入整数或 RGB 色值。Enter 应用到面板草稿，Tab 跳到下一项，Esc 取消本次输入。支持 Ctrl+A、Ctrl+V、方向键、Home、End 和删除。Ctrl+Z / Ctrl+Y 只操作粒子草稿，最多撤销 48 步。
4. 左侧默认停在第 16 步。点击时间条跳到 0–120 步。未输入文字时，空格播放 / 暂停，← 和 → 逐步检查，Home 和 End 跳到首尾。修改字段并确认后，会使用新草稿重新计算同一时刻。预览控制不写盘、不改变撤销历史。
5. Ctrl+S 保存到工程。普通 Play 和离线包需要重新启动完整 Play 或重新构建。已启用粒子的 Windows Live 可直接接收新参数。

## 一边运行一边改

先启用粒子并保存，启动 **Asset Live**。重新打开面板，修改颜色或切换 Canvas，按 Ctrl+S。底部显示的“已保存”只代表磁盘写入；**Live 已发布**取自引擎确认行，显示版本、倍率、资源组和 FX:World / FX:Canvas / FX:Off。发布并不保证 GPU 已画出下一帧；请在玩家窗口确认。面板自己的逐帧预览不会控制游戏时钟。

- 若启动时未启用粒子，播放器会裁掉模块；第一次启用需保存并重启 Live。关闭时请取消勾选并保存，不要删除文件：删除会让新发布回到该玩家构建时的配置。
- 有效配置改变时只重建发射器。调整倍率或资源组不会清空现有粒子。无效更新保留旧效果。BPK3 不携带粒子字段，因此不会显示 FX 标签。
- 发布版使用引擎的 BPK4 签名数据目录，需自行配置分发。Android 使用 Vulkan，设备端需重新验收。Web 使用 WebGPU。iOS 导出含 Metal 源码，仍需在 Mac 上构建和真机验证。此流程不下发代码。

预览用随 Editor 一起编译的 `BlackEngine/packages/player-emitter`，只读取参数，不执行工程脚本。它用 60 Hz 逻辑步并限制每次刷新最多追赶 6 步，失焦后不追赶长时间积累的帧。激活数为真实模拟数量，网格按发射器中心做 XY 正视投影，最多均匀取样 512 点，用简化的像素方块表达大小与颜色。屏幕外的点会被裁剪。游戏中的位置、深度遮挡、混合与相机效果仍需在实际游戏查看。

## 数据与边界

例：3D 默认配置。2D 新建时 `canvas` 为 `true`、`y` 为 0。

```json
{
  "format": "blackengine.particles/1",
  "enabled": true, "canvas": false,
  "seed": 233, "count": 48, "life": 48, "interval": 24,
  "x": 0, "y": 1000, "z": 0, "rgb": "FFB84D"
}
```

| 参数 | 接受值 |
| --- | --- |
| seed | 1–2147483646 |
| count | 每次发射 1–4096；粒子池容量 4096，超出部分截断 |
| life / interval | 生命周期与发射间隔，各 1–3600 个逻辑 tick |
| x / y / z | 各 −1000000 至 1000000，整数千分单位 |
| rgb | 六位十六进制，不带 #，大小写均可 |

11 个字段全部必填，禁止未知或重复字段。使用无 BOM UTF-8，不超过 4096 字节，键和字符串使用示例中的 ASCII 字面量，不使用转义写法。链接、非法数据或超限会阻止写入，不会用默认值覆盖。修复后点 Reload / 重载。

保存时在编辑器互斥锁内复查原文件 SHA-256，再用同目录临时文件原子发布。外部改动、新建或删除引发冲突时保留草稿和外部文件；先点 **Copy draft / 复制草稿**，再确认重载并手工合并。未共用锁的外部进程仍有最后检查到替换之间的竞争窗口。脏草稿关闭与重载都需要再次点击确认，Esc 取消确认。

## 验证

在编辑器仓用 PowerShell 7 运行：

```powershell
../wang/target/release/wang.exe test tests/Particles.test.wang
../wang/target/release/wang.exe test tests/Particles.test.wang --native
../wang/target/release/wang.exe test tests/ParticlePreview.test.wang
../wang/target/release/wang.exe test tests/ParticlePreview.test.wang --native
pwsh -NoProfile -File tests/particles.ps1
```

默认测试只写 `build/particles-<guid>` 下的一次性工程，编译原生 Wang 窗口，用本窗口消息测试真实命中、字段、保存和冲突，采集英中 GPU 截图、核验色样像素，并调用相邻引擎的读取器检查交付数据。不安装、不启动工程代码。

另跑 `pwsh -NoProfile -File tests/particles.ps1 -Live` 会显式执行临时 3D 模板，核对同一玩家 PID、签名版本、玩家日志和像素变化。证据见该次目录的 live.log、pixels.json、world.png 和 canvas.png。
