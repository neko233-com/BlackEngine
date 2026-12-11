# camera_stack — URP 风格相机栈（纯 Wang）

文件：`src/render/camera_stack.wang` / `tests/camera_stack.test.wang`。本车道仅新建这三个文件之一组，未改 `interface-lock.md`、`engine_frame.wang`、`gpu_*.wang`、`scene.wang`、`post.wang`、`virtual_camera.wang`。新增 API 不修改任何已冻结签名，故无需更新接口锁；若整合者要冻结本节，需由整合者写入公共契约。

状态：`[implemented]`（solid + none 合成）；skybox `[blocked]`：无天空盒采样源，显式报错不静默降级。

## 模型

- `CameraStack { name, entries: List<StackEntry> }`：1..4 个条目。`stack_add` 第 5 个返回错误字符串，不追加。
- `StackEntry { id, name, priority, enabled, viewport: bmath.Rect, clear, clear_color, order, source, has_target, target, scale, shot, has_shot }`
  - `viewport`：归一化 `bmath.Rect(x,y,w,h)`，Unity `Camera.rect` 约定，**y=0 在底部**。
  - `clear`：`"solid"`（区域先填 `clear_color` 再合成）或 `"none"`（直接叠加）。`"skybox"` 显式拒绝。
  - `source`：相机已渲染的输入图， resolve 不修改它。
  - `target`：可选离屏图；`has_target=false` 时合成到 `main`。
  - `scale=true`：源图整数最近邻缩放到视口矩形；`scale=false`：1:1 裁剪写入（超出源尺寸的部分保留 clear/底图）。
  - `shot/has_shot`：`entry_from_vcam()` 从现有 `VirtualCamera` 取 id/name/priority/active/shot；`entry_camera()` 桥回 `scene.Camera`。不改动 camera 模块。
- `StackScratch { order }`：复用排序索引缓冲，`stack_scratch_new()` 建一次跨帧复用，resolve 内零图像分配。
- `ResolveStats { ok, error, total, enabled, drawn, skipped, screen, offscreen, clear_pixels, blit_pixels, frame_hash, order_text }`；`stack_describe()` 打印统计。

## 定点与顺序

- 归一化 → 像素：`v * 10000` 四舍五入为整数定点，再 `fixed * size / 10000`。所有像素运算 `int64`，无浮点进入合成内层。
- 视口像素矩形 `viewport_pixels(vp, w, h) -> PixelRect{x,y,w,h}`，y 翻转到底部原点：`y = h - vp_fixed(y+h) * h / 10000`。
- 稳定排序：priority **升序**，同 priority 按注册序 `order` 升序；因此高 priority 后画，重叠区覆盖低 priority。禁用条目不进排序。
- 校验先于写入：条目数 1..4、clear ∈ {solid,none}、归一化矩形 0..1 且 w/h>0、source/target 非空、main 非空。越界返回 `ok=false` + 明确错误串，不降级。

## 验证（本机实跑，2026-12-11）

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src/render/camera_stack.wang
& $w check tests/camera_stack.test.wang
& $w test tests/camera_stack.test.wang -j 1 -v
& $w test tests/camera_stack.test.wang -j 1 --native
```

- `check`：`ok: 13 module(s), 295 function(s), 31 struct(s)`（模块）/ `ok: 14 module(s), 306 function(s), 31 struct(s)`（测试）。
- 解释器：`9 passed, 0 skipped, 0 failed, 9 total`。Native AOT：`native: 9 passed, 0 failed, 0 unsupported, 1 file(s)`。
- 测试自打印数字（节选）：
  - `stable_order: first=0,1,2 after_priority=2,0,1,3 drawn=4`
  - `overlap: blit_px=128 centre=200 frame_hash=-5047359603480119`（8×8 红/蓝全屏：高 priority 蓝覆盖中心）
  - `viewport: x=0 y=4 w=4 h=4 blit_px=16`
  - `offscreen: screen=0 offscreen=1 main_hash=5162378925644708 target_hash=-2778945849681890`
  - `solid_clear: clear_px=16 blit_px=68 cleared_px=255 outside_px=13107200`
  - `skybox: camera_stack: clear mode 'skybox' not supported (only solid|none)`
  - `camera_stack determinism: order=3,2,1,0 blit_px=64 hash1=-358905792757566 hash2=-358905792757566`
  - `count_reject: camera_stack: camera stack supports 1..4 entries, got 0 | ... got 5`
  - `vcam_wiring: id=7 priority=12 enabled=false cam_x=1.0`

## 限制

- 只支持 solid/none clear；天空盒未实现（显式报错）。
- 合成只处理 RGB，不写深度；离屏目标与主目标的尺寸可不同（视口按各自目标尺寸换算）。
- 无真相机渲染接入：entry 的 `source` 由调用方先渲染好；本模块只做排序 + 视口合成。