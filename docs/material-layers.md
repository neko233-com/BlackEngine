# 一次绘制多个贴图层

示例：[资源组](../assets/layers.graph.json) → [场景](../assets/layers.scene.json) + [暖色组](../assets/warm.layers.json) 或 [冷色组](../assets/cool.layers.json)。第 1 层是旋转立方体，第 2 层是静止金字塔。地面和青色方块没有绑定贴图。所有不透明三角形共用一组顶点和一个 GPU 纹理数组，不按实体切换纹理或提交绘制。

## 最小编辑流程

```powershell
pwsh -NoProfile -File tools/read-graph.ps1 assets/layers.graph.json -Inspect -AssetGroup main
pwsh -NoProfile -File tools/read-graph.ps1 assets/layers.graph.json -Impact warm
pwsh -NoProfile -File tools/player.ps1 windows -Graph assets/layers.graph.json -VerifyInstall
pwsh -NoProfile -File tools/live-graph.ps1 -Graph assets/layers.graph.json -Launch
```

- **改一个颜色**：只改 `assets/stone.texture.json` 的调色板。保存后仅重烘焙 `warm`。改共用的 `player.texture.json` 会同时重烘焙 `warm`、`cool`，不会重做音效和几何。上面的反查命令接收资源 ID，不是子文件路径。
- **换一组**：把图的 `default` 从 `main` 改为 `night`，金字塔切换为玉色。预览命令不要固定 `-AssetGroup`。保存了半截 JSON 时保留上一次有效画面，修复文件后无需重启。
- **改绑定**：只改场景中相应 ID 的行。示例中节点 2 的 `"layer":2, "spin":false, "tint":false` 分别指定贴图、是否自转、是否接受共享 BE1 底色。三个属性互相独立；ID 1 默认 1/true/true，其他默认 0/false/false。0 不采样，1..64 对应数组序号。不要手改顶点或生成包。

## 移除材质

要保留网格但移除材质，删除节点的 `rgb`、`layer`、`spin`、`tint` 四个字段，写入布尔值 `"material":false`。例如：

```json
{"id":1,"name":"Cube","mesh":"cube","position":[0,0,0],"scale":[1,1,1],"material":false}
```

图元和 GLB 都按白色底色 `FFFFFF`、第 0 层、不自转、不接受染色烘焙，保留父子变换和 actor。ID 1 也一样。读取工具会在内存中补齐渲染值，不要把补齐后的字段写回源场景。重新添加材质时移除标记，填写六位 `rgb` 并按需设置其余三个字段，恢复上面的默认规则。空物体不能写该标记。标记写成 true、null、数字或字符串，或与任一材质字段同时出现，即使字段值为 null、false 或 0，均拒绝读取。旧读取器不识别标记，BE2 格式不变。

无窗口验证：`pwsh -NoProfile -File tools/test-removed-scene-material.ps1`。该脚本对比实际烘焙的图元、GLB 与层级结果，逐顶点核对颜色及绑定码，并检查错误输入不替换上次成功产物；不启动玩家。

## 数据与切换边界

`texture` 可指向单图（BTX1），或一个 `be.layers/1` 文本表（BTX2）。表内 2..64 项，按 1..N 连续编号；每项只引用同尺寸 PNG 或调色板，路径相对表目录。每项 `source` 也可写 `guid:<32位小写UUIDv4>`，由 `tools/texture-import.mjs` 在烘焙时通过表目录下已验证的 `.meta` 侧车解析为实际文件路径（见 [资产 GUID](asset-guid.md)）；旧路径写法不变。不可嵌套表、越级或经过链接。缺省白图深度为 1。宽高各 1..2048，合计最多 4194304 像素；含头最多 16777228 字节。格式见 [接口锁 4.48–4.50](interface-lock.md)。

使用第 2 层及以上时，不能独立更新 BE2。构建、[BE4 发布](bundles.md)及激活时校验几何所需的最高层与同代贴图深度，不能把缺层当白图。首包可离线运行。BTX2 是一个资源，下载按内容块复用，GPU 切换时上传完整数组，并非按层局部更新。当前是平面投影、线性重复采样，不含模型 UV、mipmap、PBR 材质图、多场景驻留或脚本状态迁移。

## 复验与结果（2026-12-12）

先按 [README](../README.md) 将示例参数替换为 `-Graph assets/layers.graph.json` 构建四端，Windows、Android 加 `-VerifyInstall`。以下为本机证据，不是跨设备性能基线。

| 宿主 | main → night 变化像素 | 目标以外 | 本机记录 |
|---|---:|---:|---|
| [Windows 安装版](windows-player.md) 320×180 | 1406 | 0 | `build/windows/installed/layers.json` |
| [MuMu Android 15 x86_64 隔离测试包](android-player.md) 2560×1440 | 86825 | 0，投影边缘容差 1 px | `build/android-layers/pixels.log` |
| [Edge WebGPU](webgpu-web-validation.md) 1280×720 | 22352 | 0 | `build/web/layers/webgpu-layers.json` |

三端均验证坏包不覆盖当前画面及离线恢复。MuMu 另实装最终 APK，设备文件哈希相同，冷启 202 ms。iOS 仅检查 Xcode 工程源包与内置数据，未编译、签名或真机运行。

```powershell
pwsh -NoProfile -File tools/test-materials.ps1 -CheckAppleExport
pwsh -NoProfile -File tools/test-live-graph.ps1 -Layers
node --test tools/texture-import.test.mjs tools/audio-import.test.mjs web/catalog.test.mjs web/layers.test.mjs
pwsh -NoProfile -File tools/verify-player-texture.ps1 -Texture assets/warm.layers.json -Installed
pwsh -NoProfile -File tools/verify-player-texture.ps1 -Audio assets/player.audio.json -Installed
```

- 材质回归覆盖 26 个拒绝用例。安装版预览 PID 22792 连续接受 3 代：空白编辑不推进版本、坏调色板不换画面、修复后只取 1 块 524 字节并复用 3 块，恢复后整帧与原图一致。日志：`build/test-live-nested.log` 指向本次详细记录。
- Windows 分发版、安装版、APK、Web、iOS 源包中 BTX2 均 524 字节，SHA-256 `0F4289030E102E9059A7B8AAF9ECCE97B53A795EA1A3086DBA08F261E497BF21`；BAK1 均 53020 字节，SHA-256 `09FFF018088CD378964256358AB79319C3956A8C799E0533788C6B3D14B48D9A`。
