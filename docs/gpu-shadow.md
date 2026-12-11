# gpu_shadow —— Vulkan D32 深度纹理 + 2×2 PCF 阴影闭环

实现：`src/graphics/gpu_shadow.wang`（纯 Wang + Vulkan FFI，无 C/C++ 源文件）。
测试：`tests/gpu_shadow.test.wang`。本文件只描述会改变行为的事实。

## 1. 语义

`pub fn shadow_probe(size: int64) -> ShadowFrame`

一次调用内跑完两个离屏 pass，创建/销毁全部 Vulkan 资源，无全局可变状态。
`ShadowFrame` 关键字段：`ok/error`、`device_result/submit_result/wait_result`、
`covered_pixels/lit_pixels/shadow_pixels/edge_pixels/pcf_levels`、
`max_diff_byte/avg_diff/mismatch_pixels`、
`depth_clear/depth_tri0/depth_tri1/depth_tri2/depth_other`、`img`。

几何是三个**不重叠**的光空间 NDC 三角形，z 分别为 0.25 / 0.55 / 0.85。
顶点直接写在光空间，等价于"世界点 × light VP"中 light VP 取恒等映射；
GPU 与软件用同一组 `(nx,ny,lz)` 做逐点对照。


| 三角形 | 顶点 (x,y) | 深度 (Vulkan NDC [0,1]) |
|---|---|---|
| T0 | (-0.9,-0.9) (0.1,-0.9) (-0.9,0.1) | 0.25 |
| T1 | (0.1,-0.9) (0.9,-0.9) (0.9,0.1) | 0.55 |
| T2 | (-0.9,0.1) (0.9,0.1) (0.0,0.9) | 0.85 |

- **深度 pass**：`D32_SFLOAT`（format 126），`DEPTH_STENCIL_ATTACHMENT(32) +
  SAMPLED(4) + TRANSFER_SRC(1)`，aspect mask 2，OPTIMAL tiling；render pass 只有
  一个深度附件，`pDepthStencilAttachment(@48)`，clear depth=1.0，
  depthTest/depthWrite/LESS 全开，无颜色附件；只绑定 vertex stage。
- **barrier**：深度 `DEPTH_STENCIL_ATTACHMENT_OPTIMAL → SHADER_READ_ONLY_OPTIMAL`
  （ACCESS_DEPTH_WRITE → ACCESS_SHADER_READ，STAGE_LATE_FRAGMENT → STAGE_FRAGMENT）。
- **主 pass**：**同一组三角形、同一顶点缓冲**，RGBA8 颜色附件，无深度测试/附件。
  顶点把光空间 NDC 通过 uv 传给片元；片元用 combined image sampler（binding 0，
  CLAMP_TO_EDGE + NEAREST）在 uv、uv+(1/n,0)、uv+(0,1/n)、uv+(1/n,1/n)
  四点采样深度纹理，与常量接收面深度 `REF_LZ=0.4` 比较（`<=` 为 lit），
  四点平均得 lit∈{0,.25,.5,.75,1}，写成灰度 RGBA8。
  UBO（binding 1，vec4 = `(1/n, 1/n, REF_LZ, GPU_BIAS)`）传采样步长与基准深度。
- **回读**：颜色与深度都 copy 到 host-visible buffer；颜色转 `image.Image`；
  深度按位型统计 clear/T0/T1/T2/other；每个非清屏像素与软件
  `render/shadow.wang` 的 `shadow_sample` 逐点对照。
  软件深度图由相同三三角形在相同 NDC 下独立光栅化得到，**z 换算为软件
  `[-1,1]` 口径**（`2*z_gpu-1`），`lz_sw = 2*REF_LZ-1 = -0.2`；
  GPU bias `0.009`（[0,1]）与软件 bias `0.018`（[-1,1]）等价。

失败显式：`ok=false` + `error` 写明阶段，不静默降级；loader 缺失时 error 为
`vk.vulkan_loader_missing()` 原文。所有 `Ptr.Resolve` 的 DLL 名和导出名均为字面量
（native AOT 要求）。

## 2. 命令

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\graphics\gpu_shadow.wang
& $w check tests\gpu_shadow.test.wang
& $w test tests\gpu_shadow.test.wang -j 1
& $w test tests\gpu_shadow.test.wang -j 1 --native
```

## 3. 实测数字（本机 RTX 2080 SUPER，64×64）

` describe` 原文（解释器与 native 一致）：

```
gpu_shadow: 64x64 submit=0 wait=0 covered=1697 lit=1169 shadow=465 edge=63 pcf_levels=4 depth[clear=2399 t0=528 t1=423 t2=746 other=0] max_diff_byte=0 avg_diff=0.0 mismatch=0
```

解释：

- `device/submit/wait = 0/0/0`；深度回读四类之和 = 4096，`other=0`。
- `covered = t0+t1+t2 = 1697`；`lit = t1+t2 = 1169`（0.4 > 0.55/0.85 不成立）；
  `shadow + edge = t0 = 528`（0.4 > 0.25+0.009 成立，三角形边缘产生 63 个 PCF 灰像素）。
- GPU PCF 灰度值与软件 `shadow_sample` **逐点完全一致**：
  `max_diff_byte=0`、`avg_diff=0.0`、`mismatch_pixels=0`。
- 双跑 `image.frame_hash` 相同且非 0；`covered`、`max_diff` 也相同。
- 解释器 4/4（双跑用例约 8.6 s，其余各 1–5 s），native AOT 4/4。

### 调试期踩坑（都已修，写在这里防止回退）

1. SPIR-V 头部顺序必须是 Capability → MemoryModel → EntryPoint；
   只写 Capability 会被 `spirv-val` 报 `EntryPoint cannot appear before the memory model`。
2. combined image sampler 全局变量必须 `OpLoad` 成值后再喂
   `OpImageSampleImplicitLod`；直接传变量 id 报 `Expected Sampled Image to be of type OpTypeSampledImage`。
3. `VkSamplerCreateInfo.addressModeU/V/W` 偏移是 28/32/36（16/20/24 是 mag/min/mipmap filter）；
   结构体必须先清零，否则 `flags` 带随机位触发 subsampled 校验错误。
4. `VkImageMemoryBarrier.subresourceRange.aspectMask` 对 D32 必须是 2（DEPTH），
   用 1（COLOR）会让 layout 转换根本不生效，采样时报 layout mismatch。
5. 软件深度图必须用像素中心 → NDC（`2*(p+0.5)/n-1`）做重心测试，且存的 z 必须换算到
   `[-1,1]`；否则软件对照会把整片 T0 误判为 lit（曾得 `max_diff=255, mismatch=528`）。

## 4. 验收映射

| 任务项 | 状态 | 证据 |
|---|---|---|
| 三个不重叠三角形进 D32 深度纹理 | [implemented] | `gpu_shadow_frame_valid`，`depth[t0=528 t1=423 t2=746 other=0]` |
| 主 pass 同几何 + 光空间坐标 2×2 PCF + RGBA8 回读 | [implemented] | `lit=1169 shadow=465 edge=63 pcf_levels=4`，片元 SPIR-V 四点采样 |
| 与软件 `shadow_sample` 逐点对照 | [implemented] | `max_diff_byte=0 avg_diff=0.0 mismatch=0` |
| 双跑确定性 | [implemented] | `gpu_shadow_double_run_hash`，`frame_hash` 相等且非 0 |
| FFI 名全部字面量 | [implemented] | 实现内全部 `Ptr.Resolve("vulkan-1.dll", "vkXxx")` |
| Vulkan 测试保护 | [implemented] | 4 个 GPU 用例中 3 个以 `if !vk.linked() { return; }` 开头 |
| 解释器 + native 双套件 | [implemented] | 4/4 与 4/4 |
| validation layer | [implemented] | `VK_LAYER_KHRONOS_validation` 下 `vkCreateShaderModule` 无 spirv-val 错误，无 VUID 报错 |

## 5. 边界 / 阻塞

- 本车道只拥有三个新文件；**PNG 落盘未做**，非黑验证以 `image.frame_hash != 0`
  与 lit/shadow/edge 计数代替。需要产物 PNG 的由整合者用 `gs.shadow_probe(64).img`
  写盘（例如 `image.save_png`）。
- 内嵌 SPIR-V 是离线生成后粘进源码的 hex；仓库内不含生成脚本，验证手段是
  validation layer 的 spirv-val + 真实 Vulkan 管线创建 + 出图，而非独立 `spirv-val` 命令。
- 只做 64×64 离屏回读；未接 swapchain present，未做多级 PCF / 软阴影过滤半径。
- 输入是固定的三个三角形与常量接收面，不读墙钟、不读随机源，确定性可复现。