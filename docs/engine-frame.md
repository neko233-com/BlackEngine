# 多 pass 引擎帧

实现：`src/render/engine_frame.wang`。状态口径见 `docs/unity-parity.md`。

## 1. 链路

`engine_frame(scene, camera, w, h, out_path)` 串起已验证的 GPU pass：

1. `gpu_scene.scene_frame`：顶点缓冲（vec4 pos + vec2 uv）+ UBO viewProj + albedo 调色板纹理，离屏 RGBA8，真 tonemap。
2. `gpu_depth.depth_probe`：D32_SFLOAT 深度附件，LESS 遮挡。
3. `gpu_shadow.shadow_probe`：深度图 + 2×2 PCF，与软件 `shadow_sample` 对照。
4. `gpu_post.post_probe`：全屏 tonemap，与 CPU `post.tonemap` 对照。
5. `gpu_ui.ui_probe`：UI batch quad 的 GPU/软件基线。
6. 合成：scene tonemap 为底，depth 16% 叠加，UI 75% 叠加，纯整数运算；`final_hash` 逐位确定。

**诚实边界**：shadow 模块目前只暴露统计（lit/shadow/edge），不暴露颜色图，因此合成只记录阴影统计，不伪造阴影遮罩。大核 PCF / PCSS / 真场景阴影接入仍 `planned`。

## 2. 验收

| 项 | 状态 | 证据 |
|---|---|---|
| 五 pass 全部成功 | done | `tests/engine_frame.test.wang` 4/4（解释器 + native AOT） |
| GPU/软件场景覆盖、颜色一致 | done | `color_match > 0`，scene pass 独立 100% 对照 |
| depth diff = 0 | done | 断言 `depth_diff_pixels == 0` |
| shadow 与软件零误差 | done | `shadow_max_diff == 0` |
| UI 零不匹配 | done | `ui_mismatch == 0` |
| 双跑 hash 一致 | done | `engine_frame_is_deterministic` |
| PNG 落盘 | done | `build/shots/engine-frame.png`，9332 B，签名 `89504e47` |
| 解释器 + native AOT | done | 4/4 双端；透视路径精确指纹见 [视觉验收](visual-verification.md) |

## 3. 未做

- 真 URP 风格 SRP 资产/多相机栈/后处理体积。
- 阴影图颜色输出与合成。
- 大场景/多材质/多光源。
