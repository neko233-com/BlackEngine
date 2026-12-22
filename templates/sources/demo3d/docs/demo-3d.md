# Demo3D 设计说明（二次元 / cel 版）

## 目标

纯 Wang、确定性、可离屏验收的小型 3D 玩法 + **二次元渲染**，作为 Android APK + adb + MuMu 视觉验收的准备件。
主体走软件光栅，无 GPU 依赖，因此无需 `vk.linked()` 保护；APK / 无 GPU 环境同样可跑。

## 状态机（玩法未改）

```
State { t, yaw, cam_yaw, px, py, pz, score, flash, targets:List<Target> }
Input { dx, dz, orbit, action }
step(s, input, dt) -> State    // 纯函数，克隆状态后修改返回
```

- `yaw` 每帧固定 `dt * 1.1` 自增（旋转立方体）
- `cam_yaw` 由 `orbit` 驱动相机环绕
- `px/pz` 由 `dx/dz` 以 `4.8 * dt` 移动，钳制在 ±3.1
- `py` 是 `0.55 + 0.07*sin(t*3)` 的确定性浮动
- `action` 时对每个未拾取目标做 XZ 距离判定，< 0.95 则 `taken=true`、`score+=1`、`flash=0.5`
- `flash` 按 `dt` 衰减；无墙钟、无随机源

## 二次元渲染（`src/Anime3d.wang`）

公开 API（PascalCase）：

| 函数 | 作用 |
|---|---|
| `Anime3DPalette(index)` | `0`=赛博都市（4 级色阶），`1`=幻想森林（3 级色阶） |
| `Anime3DOutline(enabled, thickness)` | 描边配置，thickness 钳制 1..3 |
| `Anime3DToonLevel(intensity, levels)` | 漫反射 `[0,1]` → `0..levels-1` 离散色阶 |
| `Anime3DShade(baseRGB, intensity, levels)` | 基色 × 量化色阶，输出打包 RGB8 |
| `Anime3DRender(img, scene, stats, palette, outline)` | 完整 cel pass，返回 `AnimeStats` |

`AnimeScene` 是 `demo.State` 的纯数据快照（`demo.to_anime_scene`），避免循环 import。
渲染核心纯计算：不读 fs、不读墙钟、不用随机源、无可变模块全局；时间/种子由 `AnimeScene.t` 传入（星星位置由整数种子决定）。

管线：

1. 天穹：逐行 `lerp(skyTop, skyBottom)` 渐变 + 确定性太阳圆盘 + 种子驱动星点；同时重置深度缓冲
2. 相机：`radius 7.2`、`pitch 0.46`、`camYaw` 环绕，`look_at(0,0.55,0)`；`perspective(58deg, aspect, 0.1, 100)`
3. 几何：6x6 棋盘地面 + 7+7 细网格条 + 8 座雾色远景尖塔（高度按 index）+ 3 座目标金字塔（命中后变地面标记）+ 玩家立方体
4. 每三角：世界法线翻向外侧 → `diff=max(0,dot(n,L))` → `Anime3DShade` 量化为 3/4 级 **toon ramp** → **rim light**（`1-dot(n,V) > 0.55` 时向 rim 色插值）→ **卡通高光**（`dot(n,half)>0.82` 时向 highlight 插值）
5. 远到近深度排序 + 屏幕空间重心填充 + 逐像素深度测试（`frame.draw_triangle`）
6. **描边**：屏幕空间边缘检测。先用 `frame.copy_rgb` 做快照，比较右/下邻像素的 RGB 曼哈顿距离 > 48 则写轮廓色；快照保证结果顺序无关（非级联）
7. **命中特效**：`flash>0` 时在首个被拾取目标周围画 12 个确定性火花方块，颜色在 `accent`/`highlight` 间交替
8. **像素风 HUD**：带边框的得分面板、角标、命中上下闪条，最后绘制（不被描边覆盖）

`AnimeStats` 暴露 `toonBands`（实际用到的色阶数）、`outlinePixels`、`sparkPixels`、`rimFaces`、`specFaces`。

## 确定性

- `run_demo` 对同一组三状态渲染两遍，逐帧比较 `frame_hash`；不一致写 -1 并使 `hash_stable=false`
- 三帧哈希互不相同（旋转 / 移动 / 命中均可从像素验证）
- `palette_hash_changed`：同一 start 场景切到调色板 1 后 `frame_hash` 必须变化
- 测试双跑 `step` 输入流逐字段比对；`shot_check.inspect_header` 校验三张 PNG 签名/尺寸，`inspect` 完整解码起始帧并计非黑像素（解释器里全解码三张太慢）

## 验证命令

在 BlackEngine 根目录将 `$project` 设为新建工程目录。Replay 用本机 AOT 渲染三个场景。Test 会再次生成回放，并检查同一目录的图像。

```powershell
pwsh -NoProfile -File ./tools/templates.ps1 -Action Check -Project $project
pwsh -NoProfile -File ./tools/templates.ps1 -Action Replay -Project $project
pwsh -NoProfile -File ./tools/templates.ps1 -Action Test -Project $project
```

## 限制

- 无真实键盘 / 触摸输入：由宿主把输入映射为 `Input` 传入 `step`
- 无 GPU / Vulkan / 纹理 / 真实阴影；刻意保持软件路径以保证 APK 可跑
- 描边是简化屏幕空间边缘检测，不是 inverted hull；无抗锯齿
- PNG 为 stored DEFLATE（无压缩），只保证像素正确与可解码；只在 `ImageIo.wang` / `run_demo` 落盘
- 三帧均为 1920×1080 横屏。投影使用实际宽高比，单元测试仍保留独立小样本。
- native AOT：macOS 上已编译回放入口，尺寸、RGB 缓冲、命中火花和渲染特征用例通过。其他宿主未验证。
- APK / adb / MuMu：[blocked] 本机未安装、未执行