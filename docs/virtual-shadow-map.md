# Virtual Shadow Map 页规划与缓存

`src/render/VirtualShadowMap.wang` 是 UE5 Virtual Shadow Map 思路的 **CPU 控制层**：每帧接收带优先级的虚拟页请求，按物理页预算规划命中、分配、LRU 淘汰和显式拒绝。它不绘制深度页，也不创建 GPU atlas。

## 配置与键

`VsmConfigNew(page_size, physical_pages, max_virtual_pages, clipmaps)`：

- `page_size` 仅接受 256、512、1024、2048、4096。
- `physical_pages` 1..16384，`max_virtual_pages` 必须不小于物理页且不超过 65536。
- `clipmaps` 1..4。

`VsmKey(level, x, y)` 把 clipmap 层级和页坐标编码成唯一 int64；`level` 0..clipmaps-1，`x/y` 限制在 -1048576..1048575。`VsmRequestNew(level, x, y, priority)` 的 `priority` 0..1000000000。

## 帧规划

`VsmCacheNew(config)` 初始化物理槽（-1 为空）。`VsmPlan(cache, requests, frame)`：

1. 先校验 frame 严格递增、请求数量不超过 `max_virtual_pages`、层级/坐标/优先级范围；失败不改缓存。
2. 按 key 去重（先出现者优先），再按 priority 降序、同优先级 key 升序稳定排序。
3. 命中页更新 `last_used=frame`，记 `hit=true`。
4. 未命中先用空闲槽；无空闲槽时只在 **本帧未被请求** 的居民页中选 `last_used` 最小者淘汰，平局取最小槽号。
5. 所有槽都被本帧请求占满且仍有未命中时，记 `rejected`，不覆盖居民页。
6. 返回 `VsmFrame { ok, error, frame, requested, hits, allocated, evicted, rejected, resident, allocations }`；`allocations` 只包含被接受的请求（命中+新分配）。

`VsmCache.total_allocated/total_evicted/total_hits` 累积统计；`VsmClear` 清空槽与帧起点，`VsmResident` 返回当前居民数。

## 已验证

- `tests/VirtualShadowMap.test.wang`：VM 2/2，native 2/2。
- 覆盖：非法配置/坏请求不改变缓存；4 请求/3 物理页时 3 分配 1 拒绝且按优先级落槽；相同请求下一帧 3 命中 1 拒绝；切换工作集淘汰 2 页并复用最小槽号；全部槽被本帧占满时新页拒绝；重复请求去重先到优先；`VsmClear` 后从 frame 0 重新开始；累计统计。
- `src/render/VirtualShadowMap.wang --ownership` 通过。

## WebGPU 图集 / 页渲染 / 采样参考（2026-12-25）

- `web/virtual_shadow_map.mjs` 提供 `VirtualShadowMapAtlas` / `createVirtualShadowMapAtlas(device, format)`：64×32 `depth32float` 物理图集、2×2 虚拟页、2 个物理槽、绑定 0 深度纹理、绑定 1 页表 storage。页表 `[0, 0xffffffff, 0xffffffff, 1]`：虚拟页 0/3 映射到槽 0/1，页 1/2 未映射。
- 两段 depth-only 页渲染 pass 用 viewport/scissor 把同一 caster 四边形写入槽 0（清空图集）和槽 1（load 保留槽 0）；随后全屏采样 pass 按页表查物理槽，`textureLoad` 读取图集深度并与接收深度 0.8 比较。
- `web/virtual-shadow-map-smoke.html` 在 macOS M4 Chrome 硬件 WebGPU（`apple metal-3`，非回退）实测：

```json
{"ok":true,"adapter":"apple metal-3","fallback":false,"samples":{"p0Shadow":[26,26,26,255],"p0Lit":[204,204,204,255],"p3Shadow":[26,26,26,255],"p3Lit":[204,204,204,255],"p1Unmapped":[204,204,204,255],"p2Unmapped":[204,204,204,255]},"errors":[]}
```

即虚拟页 0/3 的遮挡区域为暗、遮挡外为亮，未映射页 1/2 保持亮，WebGPU error 0。

## 3D 方向光 clipmap 与缓存驱动重绘（2026-12-25）

- `web/virtual_shadow_map_3d.mjs` + `web/virtual-shadow-map-3d-smoke.html`：
  - 方向光 clipmap 两级（level0 2×2 页，每页 4 世界单位；level1 2×2 页，每页 2 世界单位），64×64 `depth32float` 物理图集（2×2 个 32×32 物理页）
  - 3D 立方体 caster 通过逐页 `mat4x4f` 投影写入脏页；全屏接收面按光空间 footprint 选 clipmap 层级、查页表并 `textureLoad` 比较深度
  - `VsmCache3D` 对应 `VirtualShadowMap.wang` 的 LRU/淘汰/脏页规则，支持 `invalidateRegion(box, basis, level)`：仅重绘受影响脏页；无失效时零重绘
- Node 测试 `web/virtual_shadow_map_3d.test.mjs`：2/2（页坐标、请求、LRU、区域失效、累计统计）。
- macOS M4 Chrome WebGPU `apple metal-3`（非回退）硬件像素读回：

```json
{"ok":true,"f0":{"dirty":4,"resident":4,"redraws":4},"invalidated":2,"f1":{"dirty":2,"resident":4,"redraws":6},"f2":{"dirty":0,"resident":4,"redraws":6},"oldPixel":[15,21],"newPixel":[9,14],"p0":{"oldShadow":[31,31,31,255],"newShadow":[219,219,219,255],"lit":[219,219,219,255]},"p1":{"oldShadow":[219,219,219,255],"newShadow":[31,31,31,255],"lit":[219,219,219,255]},"errors":[]}
```

即：首次 4 脏页全绘；移动 caster 后仅 2 页失效重绘；静止帧 0 重绘；旧阴影像素从暗变亮、新阴影像素从亮变暗、未遮挡像素保持亮，WebGPU error 0。

## 边界

- CPU 侧有页规划/缓存/淘汰；WebGPU 侧已有最小真实图集/页渲染/采样参考（2D 光照映射、固定页表和 caster），但尚未接 3D 方向光 clipmap 投影、可见性掩码、按需页重绘/缓存失效和完整场景阴影采样。
- 尚未从完整场景/相机自动生成 clipmap 请求与失效盒；`VsmCache3D` 目前由调用方传入活动页与 caster 包围盒。
- 质量档位已预留 `virtual_shadow_map`、`vsm_virtual_pages`、`vsm_physical_pages`，高/极致默认打开；`VsmConfig` 尚未自动由 `QualitySettings` 创建。
