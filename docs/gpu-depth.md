# gpu_depth —— Vulkan D32_SFLOAT 深度附件修复

## 结论

深度链路已打通。原症状是「深度 image + subpass 深度引用 + draw 让整条命令缓冲无输出」，根因不是 Wang FFI，而是 Vulkan 结构体字段/枚举填错，C 参考程序同样复现。

## validation 诊断怎么拿到

机器上没有可用 Vulkan SDK；仓库外的 `wang\build\val-layer\mingw64\bin\VkLayer_khronos_validation.dll` 加载失败（LoadLibrary 127 = ERROR_PROC_NOT_FOUND）。诊断步骤（全在临时目录，未写入仓库）：

1. 把 val-layer 的 `bin\*` 复制到 `C:\Users\14170\AppData\Local\Temp\opencode\vkval`，再用 `C:\Program Files\Git\mingw64\bin\libstdc++-6.dll` 覆盖同目录那份（随附 libstdc++ 缺导出符号，Git 那份补齐）。
2. 设环境：
   ```powershell
   $env:VK_LAYER_PATH='C:\Users\14170\AppData\Local\Temp\opencode\vkval'
   $env:VK_INSTANCE_LAYERS='VK_LAYER_KHRONOS_validation'
   $env:VK_LAYER_SETTINGS_PATH='C:\Users\14170\AppData\Local\Temp\opencode\vkval\vk_layer_settings.txt'
   ```
   `vk_layer_settings.txt`：
   ```
   khronos_validation {
       debug_action = VK_DBG_LAYER_ACTION_LOG_MSG
       log_filename = C:/Users/14170/AppData/Local/Temp/opencode/vkval/validation.log
       report_error = true
       report_warning = true
   }
   ```
3. 验证 layer 真加载：`vulkaninfo.exe --summary`。修复前 `ERROR: [Loader Message] Code 0 : Failed to open dynamic library ... with error 127`；修复后该行消失，`VK_LAYER_KHRONOS_validation Khronos Validation Layer 1.4.363` 出现在 Instance Layers。
4. 用 `wang.exe run <临时 runner>.wang` 调 `gd.depth_probe(64,48)` 复现，validation 输出直接到 stdout。

没用调试 messenger 回调：Wang FFI 只暴露 `ptr.resolve/call_*`，不能把 Wang 函数作为 C 回调传给 `vkCreateDebugUtilsMessengerEXT`。改用 layer 的 `debug_action=LOG_MSG` 走 stdout，诊断文本等价。

## validation 找到的真实错误（按修复顺序）

| # | VUID / 错误 | 真因 | 修复 |
|---|---|---|---|
| 1 | `VkAttachmentDescription-stencilStoreOp-parameter` | stencilStoreOp 填 2（非法）；color storeOp 填 1=DONT_CARE 导致读不回颜色 | load=CLEAR(1)，store=STORE(0)，stencilLoad/Store=DONT_CARE(1) |
| 2 | `VkSubpassDescription-pDepthStencilAttachment-02650` / `-04438` | 深度引用 attachment 字段没填，默认 0 → 指向 RGBA8 颜色附件，同一附件既做颜色又做深度 | `refD.attachment = 1`，layout=DEPTH_STENCIL_ATTACHMENT_OPTIMAL(3) |
| 3 | `VK_FORMAT_A8B8G8R8_SNORM_PACK32` 不支持深度 | 误把 D32_SFLOAT 当 format 52 | D32_SFLOAT = **126**（Vulkan-Headers 核实）；52 是 A8B8G8R8_SNORM_PACK32 |
| 4 | `VK_ERROR_FORMAT_NOT_SUPPORTED` / tiling LINEAR | color image helper 把 tiling 设成 LINEAR(1)，D32 深度附件不支持 | depth image 用 OPTIMAL(0) |
| 5 | `vkCmdBindVertexBuffers-pBuffers-00627` | vertex buffer usage 填 32（STORAGE_BUFFER） | VERTEX_BUFFER = **128** |
| 6 | `VkDescriptorSetAllocateInfo-descriptorPool-parameter` | 传了 slot 指针而不是 pool handle | `dp = ptr.load_ptr(dpSlot)` |
| 7 | `VkCommandBufferAllocateInfo-commandPool-parameter` | 同上，传了 poolSlot | `pool = ptr.load_ptr(poolSlot)` |
| 8 | 无 VUID，但颜色全黑 | VkClearColorValue 是 4 个 float32，不是打包 UNORM 字节 | `f32_bits(20/255), f32_bits(30/255), f32_bits(40/255), 1.0` |
| 9 | runtime `invalid arithmetic result type 'any'` | 纯字面量算术没绑定类型 | 先 `let v: int64 = ...;` 再 store |

仍有 2 条**继承性** shader validation error（来自 gpu_scene.wang 复用的 probetex SPIR-V，NVIDIA 驱动接受、实际出画）：
- `VUID-VkShaderModuleCreateInfo-pCode-08737`：Uniform block 内 mat4 缺 RowMajor/ColMajor Decoration。
- `VUID-RuntimeSpirv-OpEntryPoint-08743`：fragment Location 0 Input 在 vertex 无对应 Output。

gpu_scene 在同样两条报错下 5/5 测试通过，这两条不是深度问题。

## 关键结构偏移（实测）

- `VkAttachmentDescription`：format@4 samples@8 loadOp@12 storeOp@16 stencilLoad@20 stencilStore@24 initial@28 final@32，36 B/个。
- `VkSubpassDescription`：colorCount@24 pColor@32 **pDepthStencil@48**，72 B。
- `VkGraphicsPipelineCreateInfo`：pDepthStencilState@**80**，pColorBlend@88，layout@104，renderPass@112，basePipelineIndex@136。
- `VkPipelineDepthStencilStateCreateInfo`：sType=25，depthTestEnable@20，depthWriteEnable@24，depthCompareOp@28（LESS=1），88 B。
- `VkClearValue`：color float32[4]@0..15；depth float32@16，stencil@20；两个附件传 32 B。
- `VkImageCreateInfo.tiling`@52：OPTIMAL=0，LINEAR=1。D32 深度附件只能 OPTIMAL。
- `VK_BUFFER_USAGE_VERTEX_BUFFER_BIT`=128（32 是 STORAGE_BUFFER）。

## 像素数字（64×48 = 3072 像素，RTX 2080 SUPER）

开启深度测试（正确）：
```
gpu_depth: 64x48 submit=0 wait=0
A[clear=2045 far=400 near=627 other=0]
B[clear=2045 far=400 near=627 other=0]
diff=0 depth[clear=2045 far=400 near=627 other=0]
```
- far z=0.8（绿），near z=0.2（红），两三角形重叠。
- A 先画 far 再画 near；B 先画 near 再画 far。`diff=0` 说明 B 中后画的 far 在重叠区被 LESS 拒绝。
- 深度图回读：clear=1.0 共 2045，z=0.8 共 400，z=0.2 共 627，与颜色分类完全一致。

对照实验（临时把 depthTestEnable/depthWriteEnable 设为 0）：
```
A[clear=2045 far=400 near=627 other=0]
B[clear=2045 far=852 near=175 other=0]
diff=452 depth[clear=3072 far=0 near=0 other=0]
```
无深度测试时后画的 far 覆盖重叠区，B 与 A 差 452 像素，深度图全 1.0。证实遮挡来自 LESS 深度测试。

## 测试

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\graphics\gpu_depth.wang            # ok: 5 modules, 98 functions
& $w check tests\gpu_depth.test.wang               # ok: 6 modules, 102 functions
& $w test tests\gpu_depth.test.wang -j 1            # 4 passed, 0 failed
& $w test tests\gpu_depth.test.wang -j 1 --native  # native: 4 passed, 0 failed
```

Vulkan 相关测试一律 `if !vk.linked() { return; }` 保护；loader 缺失时 `depth_probe` 返回 `ok=false` + `vk.vulkan_loader_missing()` 原文，不静默降级。