# 2D 精灵着色器

[shader2d](../packages/shader2d/src/Shader2d.wang) 提供描边、受击闪色、溶解、乘色和透明度，可在同一次精灵绘制中组合。适用于 Wang 程序已有的 `gui.Ui` 窗口与 `gui.Texture` 图集。实测 Windows x64（WGL）、macOS arm64（Apple M4 / OpenGL）与 Linux x64（X11 / llvmpipe），使用 wang-gui v0.3.3，GLSL 1.20。未接入游戏玩家、D3D12、WebGPU 或移动端后端。离线契约检查与实机编译/链接错误探针见下文“调试与诊断”（Linux x64 / llvmpipe 已实测）。

## 查看效果

在仓根使用 PowerShell 7.7。首次准备依赖按[工作区指南](unified-editor.md#升级编辑器-gui-依赖)核对锁定标签。测试脚本先核对本地缓存，不会自动下载。

```powershell
pwsh -NoProfile -File ./tools/test-shader2d.ps1
pwsh -NoProfile -File ./tools/test-shader2d.ps1 -Outline 2 -Flash 132 -Dissolve 72
```

脚本运行两项单元测试的解释器和 native 版本，再按当前主机平台检查锁定的 wang-gui 是否有对应原生后端：有后端时以独立消费者身份编译[示例](../packages/shader2d/examples/gallery/src/main.wang)，在真实窗口绘制[参考图集](../assets/sprites.png)，第一帧取 16 个固定像素，检查图集边界、透明区域、描边、闪色、溶解的三个区间、混合、原点与裁剪、后续普通绘制；第二帧按命令行参数显示四组对照，并覆盖 `build/shots/shader2d-probe.png` 和 `build/shots/shader2d.png`。当前 wang-gui 锁定版在 Windows（WGL）、macOS arm64（Cocoa/NSOpenGL）与 Linux x64（X11/GLX）实机验证通过。无对应宿主后端的主机会跳过 GPU 像素阶段，仍执行 2+2 单元测试并输出 `platform` 与 `gpu=unavailable` 原因；传入 `-RequireGpu` 可在无后端主机上直接失败。

## 接入其他 Wang 工程

参照[示例清单](../packages/shader2d/examples/gallery/wang.toml)和[锁文件](../packages/shader2d/examples/gallery/wang.lock)，把 `fx` 的 path 指向 `packages/shader2d`，消费者和库的 gui 使用相同 Git 标签与锁定提交。下例假定调用方已有窗口 v 和纹理 t，源图块位于 (96, 0)，大小 32 × 32。

```wang
import gui;
import fx;
@Version("1")

fn example(v:gui.Ui,t:gui.Texture){
    const s=fx.Create(v);
    if(s.error!=""){Io.Println(s.error);return;}
    const o=fx.Options();
    o.outline=1;
    o.outlineColor=0xa4ffde;
    o.flash=96;
    gui.begin(v);
    Assert(fx.Draw(v,s,t,o,96,0,32,32,16,24,128,128));
    gui.present(v);
    Assert(fx.Release(v,s));
}
```

连续绘制时，每个窗口创建一次 s 并复用，另用 `gui.texture_for(v,path)` 加载直通 Alpha 的纹理。只在 `gui.begin(v)` 与 `gui.present(v)` 之间调用 draw，避免嵌套其他网格、着色器和图集批次。退出前用 `fx.Release(v,s)` 和 `gui.release_texture_for(v,t)` 释放资源，再关闭窗口。上下文重建后重新创建资源。

## 参数与边界

`Options()` 返回独立的 Options 实例，字段均为 int64。`Valid(o)` 检查范围，不修改参数。

| 字段 | 取值 | 默认值 | 作用 |
| --- | --- | --- | --- |
| tint | RGB，0 到 0xffffff | 0xffffff | 原色逐通道相乘 |
| opacity | 0 到 255 | 255 | 整体不透明度 |
| flash、flashColor | 0 到 255、RGB | 0、0xffffff | 乘色后向目标色插值 |
| outline、outlineColor | 0 到 4、RGB | 0、0x42e8ff | 按源纹素半径扩展轮廓 |
| dissolve | 0 到 255 | 0 | 0 关闭，255 完全消失 |
| edge、edgeColor | 0 到 255、RGB | 24、0xffb442 | 溶解阈值上方的亮边区间与颜色 |

`Draw(v,s,t,o,sx,sy,sw,sh,x,y,w,h)` 使用左上角原点。前四个整数指定图集内的源像素矩形，后四个指定当前 GUI 原点下的目标像素矩形，宽高均须为正。点采样，沿用当前裁剪。越界源矩形、参数错误、已释放或其他窗口的资源返回 false。零透明度和完全溶解返回 true 并跳过提交。

轮廓只在源矩形内部绘制，不读取相邻图块。素材边缘请留足透明像素，半径 2 时每侧至少留 2 个源像素。半径越大，透明区邻域采样越多。溶解按图块内纹素坐标计算，移动时保持图案。调用方控制动画时间，库不读取墙钟或随机数。

## 调试与诊断

库源码 `src/Shader2d.wang` 暴露源码与离线诊断；独立消费者 `examples/diagnose` 提供纯 Wang CLI 探针。全部确定性输出，不读墙钟、不用随机源。

| 接口 | 输入 | 返回 | 作用 |
| --- | --- | --- | --- |
| `VertexSource()` / `FragmentSource()` | — | `string` | 返回实际提交给驱动的 GLSL 1.20 源码 |
| `UniformNames()` | — | `List<string>` | `atlas,crop,sheet,ink,stroke,hit,fire`，即采样与 `Draw` 上传的 uniform 契约 |
| `Inspect(vertex, fragment)` | 两段 GLSL | `Report{ok,errors,warnings,issues}` | 离线契约检查，不需要窗口或 GPU |
| `Check(v, vertex, fragment)` | 窗口 Ui + 两段 GLSL | `Probe{ok,error}` | 在活窗口上下文编译并链接，失败时原样返回驱动日志 |

`Inspect` 只检查 shader2d 契约，不解析完整 GLSL 语法或语义：
- `empty`：源码为空（每阶段独立报）。
- `missing-version`（error）：首行（去注释后）不是 `#version ...`；`version-mismatch`（warning）：不是 `#version 120`。
- `missing-main`：找不到 `main`。
- `missing-atlas`：片元未声明 `uniform sampler2D atlas`。
- `missing-uniform`：`Draw` 会以 `vec4` 上传的 `crop/sheet/ink/stroke/hit/fire` 有缺项。
- `varying-mismatch`：顶点与片元的 `varying` 名字或类型不一致（双向都报）。
- 注释里的声明不计入；逗号声明串（`uniform vec4 crop, sheet, ...;`）按声明逐个解析。

`Check` 调用 `gui.mesh_shader`（wang-gui 锁定版）拿驱动日志，成功即释放程序对象。窗口未激活时返回 `shader2d: window is not active; create and poll the window first`。`Create` 激活失败时也返回同一错误文本，不再只有 `not initialized`。

### 统一入口（BlackEngine 工具链）

仓根旧 PowerShell 入口按当前主机平台自动选路，不要求调用方拼 wang-gui 参数：

```powershell
pwsh -NoProfile -File ./tools/be.ps1 shader                 # 同 verify：10 VM + 10 native 单测 + AOT diagnose lint/probe + 16 像素
pwsh -NoProfile -File ./tools/be.ps1 shader lint            # 离线契约检查（无需 GPU/窗口，任意主机平台）
pwsh -NoProfile -File ./tools/be.ps1 shader sources         # 打印内建 GLSL 与 uniform 契约（无需 GPU）
pwsh -NoProfile -File ./tools/be.ps1 shader probe           # 实机编译/链接诊断（按主机平台选 wang-gui 宿主后端）
pwsh -NoProfile -File ./tools/shader2d.ps1 -Action probe -Json    # 机器可读一行 JSON
```

- `tools/be.ps1 shader ...` 转发到 `tools/shader2d.ps1`；`verify` 再调用 `tools/test-shader2d.ps1`。
- 选路口径：`Get-BeHostPlatform`（windows/linux/macos）→ 锁定 wang-gui 是否实现该平台宿主后端（`Test-BeWangGuiHostBackend`，检查 `src/<platform>.wang` 或单文件 `src/windows.wang` 的 `CreateWindowExW`/`mac_open`/`linux_open`）。无宿主后端时 `lint`/`sources` 仍可用；`probe`/`verify` 的 GPU 阶段输出 `gpu=unavailable` 与原因并跳过，`-RequireGpu` 直接失败，不静默降级。
- 库与 diagnose 消费者必须使用同一 wang-gui 标签/锁提交，否则入口直接报错。
- diagnose 的 `lint`/`probe` 走 `build-bin --backend native --no-plugins`（AOT）；`sources`/`lint` 默认 VM 解释器即可。Linux x64 实测 `be shader lint/sources/probe/verify` 全部通过；Windows/macOS 复用同一入口，本轮未在对应真机重跑（仅锁定 wang-gui 已有对应宿主后端的既有验证记录）。

### CLI：`packages/shader2d/examples/diagnose`

在 `examples/diagnose` 目录（消费者与库使用同一 wang-gui 标签/锁文件）：

```powershell
wang run src/main.wang -- sources                      # 打印顶点/片元 GLSL 与 uniform 契约
wang run src/main.wang -- lint                         # 离线检查内建源码
wang run src/main.wang -- lint vertex.glsl fragment.glsl   # 离线检查自定义源码；路径需在沙箱工作目录内
wang run src/main.wang -- probe                        # 实机窗口编译/链接正反例探针
```

- `lint` 输出 `lint ok=... errors=... warnings=...` 与逐条 `issue stage=... severity=... code=... detail=...`；有 error 时退出码 1。
- `probe` 依次验证：内建源码离线通过且实机编译成功；顶点语法错误、片元语法错误、varying 类型不匹配三类坏源码均被 `Check` 捕获并带驱动日志，且离线 `Inspect` 捕获契约错误。全线通过输出 `probe ok=true`，否则退出码 1。

### 实测（2026-12-19，Linux x64，Xvfb + llvmpipe）

```text
$ pwsh -NoProfile -File ./tools/test-shader2d.ps1
{"scope":"shader2d","interpreter":10,"native":10,"diagnostics":"lint+probe","pixels":16,"renderer":"llvmpipe (LLVM 15.0.7, 256 bits)","png":"/home/user/Projects/BlackEngine-dev/build/shots/shader2d.png","ms":28661}
```

- 单元测试 10 项（Options 2 + Diagnostics 8）VM 解释器与 `--native` 均为 10 passed；`examples/diagnose` 经 `build-bin` AOT 构建后直跑 `lint` 与 `probe`。
- `probe` 实测驱动诊断文本（llvmpipe 原文节选）：
  - 合法源码：`probe valid ok=true error=`
  - 顶点错误：``vertex failed: 0:4(16): error: `undeclaredSymbol' undeclared``
  - 片元错误：``fragment failed: 0:6(22): error: `alsoUndeclared' undeclared ...``
  - 链接错误：``link failed: error: vertex shader output `uv' declared as type `vec2', but fragment shader input declared as type `vec3'``
- `lint` 对缺少 uniform 的坏源码实测 `lint ok=false errors=7`（缺 atlas + 6 个 vec4）并退出码 1。
- 未验证项：本轮未在 Windows WGL / macOS 重新跑 diagnose 探针（此前 shader2d 像素路径在 Windows/macOS 已验证）；离线 `Inspect` 不捕获 GLSL 语法或未声明标识符错误，这类只有 `Check` 的实机驱动日志能发现。

