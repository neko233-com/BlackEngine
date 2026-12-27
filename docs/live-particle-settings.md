# 运行中调整粒子：BPK4

适用于 Demo3D / Demo2D **GPU gameplay 工程**。要在游戏运行中改变粒子，**先在构建时启用发射器**。运行中可以停发和恢复，不能把构建时被裁掉的模块下载回来。BPK4 是 BE4 整组更新的签名目录，不是第四种粒子文件，也不是代码热重载。

## 在 Windows 上试一次

也可以直接使用 BlackEngine-Editor 的 **Tools → Particle Inspector**：启用并保存后启动 Asset Live，再改颜色或 Canvas 并保存。底部显示最近发布的版本和 FX 状态，保存与发布分开反馈。普通 Play 和联机双席不走这个通道。

1. 在可信的测试工程里创建 [`assets/particles.json`](player-particles.md)，令 `enabled=true`。3D 可用该页示例，2D 另设 `canvas=true`。不要直接编辑模板仓库。
2. 在引擎根目录用 pwsh 7.5+ 执行以下命令。`$project` 是工程路径。保留终端和游戏窗口，在另一个终端或文本编辑器修改文件。

```powershell
pwsh -NoProfile -File tools/live-graph.ps1 -Project $project -Launch -GraphicsBackend d3d12
```

3. 将 `rgb` 改为 `"00FF66"`，或在 3D 中把 `canvas` 改成 `true`，保存完整 JSON。看到 `committed=2 elapsedMs=… speed=1 group=main particles=1 canvas=1` 表示本地更新器完成验签和组装；**不代表 GPU 已显示**。观察颜色、遮挡或位置，确认角色与分数保持。只改倍率或切换配色时，粒子继续原有序列。
4. 将 `enabled` 改成 `false` 并保存，画面不再绘制粒子。重新启用会从 tick 0 开始。**删除文件不是关闭**：下次发布改用 BPK3，恢复此玩家内置的粒子设置。若原始构建启用了粒子，删除文件后它们可能重新出现。

Live 每次会话使用独立的临时密钥、发布目录和缓存。错误草稿不会替换最后一次成功结果；修好再保存即可。若启动时未编入粒子支持，先写入有效且启用的文件，再退出并重开 Live。普通 Play 不监听修改。只在明确授权的本地可信代码预览中才使用 `-WatchCode`；它增加[玩法代码重载](native-gameplay-reload.md)，不是发布粒子数据的条件。联机双席使用同一构建，不应用各席独立缓存。

## 签发和部署

| 工程当前文件 | `publish-bundle.ps1 -Project` 输出 | 客户端处理 |
|---|---|---|
| 缺失 | BPK3 | 使用签名速度和选组，粒子恢复当前二进制的烘焙值 |
| 完整且 `enabled=false` | BPK4 | 关闭；精简包也可接受这份数据 |
| 完整且 `enabled=true` | BPK4 | 仅有粒子模块的玩家可接受，否则整代拒绝 |
| 存在但无效 | 不发布 | 纠正文件后重新发布，不回退成 BPK3 |

按[项目签名与迁移](project-signed-updates.md)准备 `$signer`（受控的 P-256 签名句柄）、专用发布目录和 SPKI DER 公钥。使用递增的 `$version`：

```powershell
& ./tools/publish-bundle.ps1 -Project $project -Signer $signer -Version $version -OutDir $feed
```

先部署不可变块和 `.becat` 目录，最后原子替换 `bundle.txt`。回滚也要用更高版本重新签发。包名由项目指定，签名使用 `BEP1:<applicationId>:` 域，Android 开发包以最终 `.dev` 包名为准。私钥不放入工程、命令行或客户端。旧读者拒绝 BPK4；升级前分开发布目录。不要向精简版混发启用粒子的版本，否则同代倍率、贴图等也不能采用。

- **Windows**：用随包的 `update-bundle.ps1`，安装版绑定项目和构建能力。仓库工具在隔离缓存验证时须显式传 `-ApplicationId`，2D 加 `-Sprites`，仅目标二进制确实含粒子时加 `-Particles`。该开关声明能力，不会注入代码。发布工具和运行时是不同进程：磁盘接受成功不等于 GPU 已切换；可用 `-Offline` 从已接受的签名记录和分块重建。
- **Android / Web / iOS 导出**：使用 `tools/player.ps1 <android|web|ios> -Project <目录> -Bundle -UpdateUrl <HTTPS根地址> -PublicKey <SPKI文件>`。没有配置更新源的普通构建不主动下载。安卓开发测试使用隔离文件源；Web 在同一事件循环中异步验证并提交 IndexedDB，然后由渲染器确认。若设备在两阶段之间丢失，缓存可能已写入，但不得报告当前帧已切换；刷新页面后重新验签并恢复。iOS 的 Metal 运行结果待 Apple 设备验证。

独立 BE1/2/3/5 通道不能改变粒子参数。`-AssetGroup` 仅固定组，不固定速度或粒子。只改参数时，内容未变的块通过重新校验可以复用；不保证没有网络请求或 GPU 资源重新上传。冷启动恢复设置，不恢复上一局的时钟、分数或粒子对象。

## 目录、时钟和所有权

首行是严格 ASCII，**共 14 项**。图节点、灰度和分块规则同 [BPK2](asset-graph.md)，头部速度为单个数字 1–4。下例与 `rgb="FFB84D"` 等价：

```text
BPK4:10000:main:1:1:0:233:48:48:24:0:1000:0:16758861
```

`speed` 之后的顺序为 `enabled, canvas, seed, count, life, interval, x, y, z, rgb`，使用规范十进制 int32，拒绝前导零、加号、`-0`、小数、指数和空字段。布尔只取 0/1；`rgb` 为 0–16777215。其余限制见[源文件字段表](player-particles.md)。2D 只能使用 Canvas，即使关闭也一样。负坐标允许，颜色不带十六进制前缀。配置只定义一个周期发射器，不下发脚本、着色器、模拟状态或存档。

主机比较十项实际配置，不比较文件时间或发布版本。配置相同继续使用原实例；配置改变只重建表现层，首批在新 tick 1 发射，2D 继承最后消费的游戏帧号，暂停时不追帧。收到 BPK1/2 还会恢复烘焙速度。错误签名、非法字段、缺块、候选准备失败时保持上版。C ABI 的 `BEParticlesCandidate` 可能返回原句柄，**不能当作新对象释放**；完整约定见[接口表 4.69](interface-lock.md)。

## 复验

在引擎根目录使用 pwsh 7.5+。Windows 原生验证需要 MSVC 和硬件 GPU；Android 需要 JDK、SDK/NDK、bundletool，MuMu 必须是获准验证的本机空闲实例。Web 需要 Emscripten、支持 WebGPU 的 Edge、Node 和可解析的 `playwright-core`。以下命令只用于测试。

```powershell
pwsh -NoProfile -File tools/windows/test-particle-settings-update.ps1
pwsh -NoProfile -File tools/windows/test-particle-settings-live.ps1
pwsh -NoProfile -File tools/windows/test-particle-settings-stripped.ps1
pwsh -NoProfile -File tools/windows/test-live-emitter.ps1 -GraphicsBackend d3d12
pwsh -NoProfile -File tools/windows/test-live-emitter.ps1 -GraphicsBackend wgl -Sprites
pwsh -NoProfile -File tools/android/verify-update.ps1
pwsh -NoProfile -File tools/android/test-particle-packages.ps1
pwsh -NoProfile -File tools/android/verify-mumu-particles.ps1 -Live
node --test web/*.test.mjs
pwsh -NoProfile -File web/test-live-particles.ps1
pwsh -NoProfile -File tools/ios/test-particles.ps1
```

需要验证真实 MSI 时，在两条 `test-live-emitter.ps1` 命令后加 `-VerifyInstall`。脚本生成全新的随机应用标识并检查未安装，验证安装目录、快捷方式和文件哈希后，运行安装版更新器与玩家，最后仅卸载该临时产品。本机 D3D12 和 WGL 两份报告分别为 `build/live-emitter/4e06b9de558d496e83594e85e2b9509a/report.json`、`build/live-emitter/18c25d0746b8498288955455cd1c3c45/report.json`，同目录保留安装与卸载日志。

**本机证据（2026-12-13）**：运行目录每次不同，不是随仓发布的资源。各栏不累计成独立端到端用例数。

| 范围 | 观察结果与本机证据 |
|---|---|
| Windows | 2D WGL、3D D3D12 各在同一个真实玩家进程中切换 5 版并读回 13 帧。精简版另拒绝 20 个非法覆盖。见 `build/live-emitter/2d3f32f842844b0a81e5d47a3487430c/report.json`、`build/live-emitter/8c5fa679a28449ceb3cd810981f9376d/report.json`。 |
| Android | JVM 验证正式发布器、提交中断、缓存恢复；普通 APK/AAB 8 包检查。MuMu 0 的 3 个随机开发包验证剔除版、3D、2D；只变速度时分别保留 241 / 360 tick，停用后 RGB 差异为 0，离线冷启从 v4 恢复，再以 BPK3 回到内置值。见 `build/mumu-particles/2b461406e878423fbc8926d86f686ac8/summary.json`。只在 x86_64 模拟器运行，ARM64 仅检查打包。 |
| Web | Edge 158，NVIDIA Blackwell，非软件回退。3D、2D、精简版共 37 次采样，另有两条设备丢失路径共 8 次，Node 28 项。见 `build/web/live-fx-f80359f686ec4552b53893ba8bd08188/proof-xImM2S/report.json`。 |
| iOS | 5 个 ZIP 和 Windows 侧桥接验证，见 `build/ios-particles/0df73c048a53460791ada554e9dc1997/report.json`。未在 Xcode 构建、签署 IPA 或验证真机 Metal。 |

以上不等于正式签名、生产 CDN、商店审核或全部硬件验证。
