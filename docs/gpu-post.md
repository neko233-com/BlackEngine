# gpu_post —— GPU 全屏 tonemap 对 CPU post 基线

## 闭环

`src/graphics/gpu_post.wang::post_probe(w,h)`：
1. CPU 生成梯度源图 `r=(x*4)%256, g=(y*5)%256, b=((x+y)*3)%256`；
2. 只读调用 `src/render/post.wang::post.tonemap()` 得 CPU 基线；
3. 源图上传为 R8G8B8A8 纹理，全屏 6 顶点 quad 经 GPU fragment 做 `c/(c+1)`；
4. `vkCmdCopyImageToBuffer` 回读，与 CPU 基线逐通道比较。

复用 gpu_depth / gpu_ui 已验证的 Vulkan helper（device、image、buffer、descriptor、全屏 quad 管线）。
`shader_hex()` 用的是 gpu_scene.wang 的 `tonemap_hex()`（已验证 shader），没有改动 gpu_scene。

## 实测数字（64×48）

```
gpu_post: 64x48 gpu_px=3071 cpu_px=3071 avg_diff=0.4959852430555556 max_diff=1
```

像素抽样（src / CPU / GPU）：
```
(0,0)   src=0,0,0        cpu=0       gpu=0
(13,7)  src=52,35,60     cpu=2825776 gpu=2826033
(26,14) src=104,70,120   cpu=4798033 gpu=4863826
(39,21) src=156,105,180  cpu=6310505 gpu=6376041
(52,28) src=208,140,240  cpu=7494267 gpu=7559804
```

差异来自 GPU float32 与 CPU 整数 `v*255/(v+255)` 的舍入；最大差 1，符合验收。

过程中发现并修复自己的两处错误：
- 全屏 quad 的 `v` 坐标误用固定 0.5（helper `write_tex_vertex` 只传 u），采样行错 → avg_diff=26.7 / max_diff=127。改为 `write_quad_vertex` 传 (u,v) 后降到 0.50 / 1。
- `0x3f800000 + 0x3f800000` 写成 0x7f800000(inf) 当 uv=1；改为 0x3f800000。

## 测试

```
wang check src/graphics/gpu_post.wang        # ok
wang check tests/gpu_post.test.wang           # ok
wang test tests/gpu_post.test.wang -j 1        # 3 passed
wang test tests/gpu_post.test.wang -j 1 --native # native: 3 passed
```

无 loader 时返回 `ok=false` + `vk.vulkan_loader_missing()`；测试用 `if !vk.linked() { return; }` 保护。