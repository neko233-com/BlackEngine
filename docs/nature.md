# Nature: skybox / terrain / wind

纯 Wang 软件侧自然模块。无墙钟、无随机源、无 host FFI；全部状态由参数显式传入。
本车道只写 `src/render/{skybox,terrain,wind}.wang`、`tests/nature.test.wang`、本文件及
`build/shots/nature-*.png`。签名为新增公共契约：整合者需把 §1 镜像进
`docs/interface-lock.md`（本车道无权改该文件）。

## 1. 公开 API（全部 PascalCase）

### skybox.wang

```wang
pub class Skybox {
    w: int64; h: int64;
    top: int64; horizon: int64; bottom: int64;   // packed RGB
    sun_x: int64; sun_y: int64; sun_z: int64;    // Q8 方向；z<0 在相机前方
    sun_color: int64;
    cloud_seed: int64;
    mode: string;                                 // "gradient" | "cubemap"
    ok: bool; error: string;
}

pub fn SkyboxNew(w: int64, h: int64, top: int64, horizon: int64, bottom: int64) -> Skybox
pub fn SkyboxSetSun(s: Skybox, x: int64, y: int64, z: int64, color: int64) -> bool
pub fn SkyboxSetMode(s: Skybox, mode: string) -> bool
pub fn SkyboxRenderTime(s: Skybox, img: image.Image, time: int64) -> int64  // 返回写入像素数
pub fn SkyboxRender(s: Skybox, img: image.Image) -> int64                   // time=0
pub fn SkyboxImage(s: Skybox) -> image.Image                                // 新建帧
```

- 渐变：顶 → 地平线（55% 高度）→ 底，逐通道整数插值。
- 云：Q8 value noise（4 次整数 hash + cubic smoothstep），覆盖阈值 140，向上混合近白。
- 太阳：屏幕空间投影 + 整数平方距离；内核半径 30 Q8、光晕 80 Q8；`sun_z >= -32` 时不画。
- `time` 为 Q8 秒（256 = 1 s），只平移云格；不会读系统时钟。
- `SkyboxSetMode("cubemap")` 返回 false 并写 `[blocked]` 错误；`SkyboxRender` 在非 gradient 模式
  返回 0，不静默降级。

### terrain.wang

```wang
pub class Terrain {
    w: int64; h: int64; heights: List<int64>;    // Q8 高度，行优先 w*h
    seed: int64; amplitude: int64; lod: int64; ok: bool; error: string;
}
pub class TerrainSample {
    ok: bool; height: int64;                    // Q8 双线性高度
    nx: int64; ny: int64; nz: int64;            // Q8，Chebyshev 归一化法线
    shade: int64;                               // 0..255，ambient 40 + Lambert
    error: string;
}

pub fn TerrainNew(w: int64, h: int64, seed: int64, amplitude: int64, lod: int64) -> Terrain
pub fn TerrainSetLod(t: Terrain, level: int64) -> bool       // 1..8，[partial] 见下
pub fn TerrainHeight(t: Terrain, x: int64, z: int64) -> TerrainSample
pub fn TerrainHeightAt(t: Terrain, x: int64, z: int64) -> TerrainSample  // 行走高度别名
pub fn TerrainRender(t: Terrain, img: image.Image, x0: int64, y0: int64, vw: int64, vh: int64) -> int64
```

- 坐标：`x,z` 为 Q8 格坐标（256 = 1 格）；查询用四角双线性定点插值。
- 越界（负坐标、或格坐标 >= `w-1`/`h-1`）返回 `ok=false` + 显式 error 文本，**不静默返回 0**。
- 法线用中心差分；Chebyshev 归一化代替 sqrt（AOT 缺 `Math.Sqrt`）；无每像素 List 分配。
- 高度场由 3 个八度的整数 value noise 生成，seed 显式；`w<2 || h<2` 或 `lod` 不在 1..8 时
  `ok=false`。
- **LOD [partial]**：`lod>1` 只让 `TerrainRender` 把采样格吸附到 `lod` 倍数（粗网格预览）；
  `TerrainHeight*` 始终是 full-res。未做 LOD 裂缝修补、四叉树或流式加载 `[planned]`。
- `TerrainRender` 是俯视着色高度图（水/草/岩/雪按高度分档 + shade），写入调用方给定的矩形，
  便于与天空/风合成一帧；不是 3D 透视地形。透视地形 + 真实材质 `[planned]`。

### wind.wang

```wang
pub class Wind { seed: int64; dir_x: int64; dir_y: int64; strength: int64; ok: bool; error: string; }
pub class WindValue { ok: bool; x: int64; y: int64; strength: int64; error: string; }
pub class WindApplyResult { ok: bool; vertices: List<float64>; moved: int64; error: string; }

pub fn WindNew(seed: int64, dir_x: int64, dir_y: int64, strength: int64) -> Wind
pub fn WindSample(w: Wind, x: int64, y: int64, time: int64) -> WindValue
pub fn WindApply(vertices: List<float64>, w: Wind, time: int64) -> WindApplyResult
```

- `x/y/time` 均为 Q8（time 256 = 1 s）；相位 = `time*4 + hash2(cell)`，整数三角波代替
  `Math.Sin`（AOT 缺该 builtin）。
- `WindSample` 返回 Q8 位移 + 0..256 阵风强度；相同 `(seed, x, y, time)` 必得相同结果。
- `WindApply` 是**纯函数**：输入三元组 `(x,y,z)`，返回新 `List<float64>`，`z` 不变；不改输入
  buffer、不改 `Wind`。顶点数非 3 的倍数返回 `ok=false` + error。
- 与 `frame_anim` / `tween` 无共享可变状态：本模块只读它们不会写；动画时间由调用方通过
  `time` 参数显式传入，不注册 tick、不读墙钟。

## 2. 能力状态

| 能力 | 状态 | 说明 |
|---|---|---|
| 程序化渐变天空 + 整数云噪声 + 太阳 | [implemented] | 双端同 hash，见 §3 |
| cubemap 采样 | [blocked] | 无 cubemap 资源加载器；`SkyboxSetMode` 显式报错 |
| 真实纹理天空 / 高级大气散射（Rayleigh/Mie） | [planned] | 未实现 |
| Q8 高度场 + 双线性行走查询 + 越界拒绝 | [implemented] | 双端同 hash |
| 俯视着色高度图渲染 + 可选粗网格 LOD | [partial] | 无透视、无裂缝修补、无流式 |
| 确定性风场 + 纯 WindApply | [implemented] | 双端输出一致 |
| GPU 路径（天空盒 cubemap / 地形 LOD / 风顶点 shader） | [planned] | 本机 Vulkan 切片可用，但本车道只做软件；未接 GPU |
| 跨平台 | [implemented] | 纯 int64/float64 Wang，无 FFI、无 OS 时钟；解释器和 native AOT 同结果 |

## 3. 验证证据（本机，2026-12-11）

命令（在仓库根目录）：

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\render\skybox.wang
& $w check src\render\terrain.wang
& $w check src\render\wind.wang
& $w test tests\nature.test.wang -j 1 -v
& $w test tests\nature.test.wang -j 1 --native -v
```

**check**：skybox `ok: 3 module(s), 41 function(s), 2 struct(s)`；terrain
`ok: 3 module(s), 38 function(s), 3 struct(s)`；wind `ok: 1 module(s), 7 function(s), 3 struct(s)`；
test `ok: 7 module(s), 121 function(s), 9 struct(s)`。

**解释器**：`7 passed, 0 skipped, 0 failed, 7 total`。
**native AOT**：`7 passed, 0 failed, 0 unsupported, 1 file(s)`（无 skipped、无 unsupported）。

双端完全相同的数字证据：

| 项目 | 数值 |
|---|---|
| skybox 帧 hash | `3662666146523916` |
| terrain 帧 hash | `-4383838644538966` |
| 合成帧 hash（time=0） | `8118440919279750` |
| 合成帧 hash（time=256） | `-8494365059057297` |
| 合成帧非黑像素 | `5184 / 5184`（96×54） |
| skybox / terrain 非黑 | `1728 / 1728`（48×36） |
| terrain 网格单元 | `187`（17×11） |
| 风 sample t0 / t128 | `(115,28)` / `(-84,-21)`，`moved=2` |
| PNG | `nature-skybox.png` 5288 B / `nature-terrain.png` 5288 B / `nature-frame.png` 15674 B |
| PNG 头 | 三张均 `89-50-4E-47-0D-0A-1A-0A`，IHDR 尺寸 48×36 / 48×36 / 96×54 |

双跑一致性：每张图都在同一次测试内渲染两次并比对 `image.frame_hash`；合成帧还用
`time=256` 验证时间输入确实改变画面（两 hash 不等）。解释器与 native 的 4 个 hash
逐位相同，是跨后端确定性的直接证据。

解释器单测耗时（供后续车道参考）：合成帧 28.5 s、skybox 8.8 s、terrain 8.9 s、
sun/time 4.3 s；native AOT 全套件数秒级。解释器约 900× 慢，故测试用小分辨率。

## 4. 已知限制 / 未验证

- AOT 缺 `Fs.Exists`、`List.Join`、`Math.Sin/Sqrt`。测试因此不用 `image_io.save_png`
  （它依赖 `List.Join`），改用本地 `png.encode` + 平衡递归拼接 + `fs.write_bytes`；
  也不调 `Fs.Exists`，直接以 PNG 字节签名校验。
- GPU / Vulkan、真实 cubemap 纹理、大气散射、透视地形、LOD 裂缝修补、风与物理系统的
  双向耦合：**未验证**（本车道未实现，见 §2）。
- 未跑全量 `be test`；按指令只跑上述三个 check + 两个定向测试文件。
- 本车道未做 git 写操作；未改 `docs/interface-lock.md` 或其他车道文件。