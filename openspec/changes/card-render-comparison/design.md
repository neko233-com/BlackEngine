## Context
CardBattle 自带软件绘制。这里独立调用 BlackEngine 的 CPU 图像、文字、SpriteMips 和 PNG 模块。
## Goals / Non-Goals
定位取景与采样问题。示例负责投影和超采样，没有衡量 GPU 速度或平台画质。
## Decisions
一行只改镜头组合，一列只改采样组合。每张卡单独生成 mip，避免图集串色。相同坐标取局部放大图。
## Risks / Trade-offs
覆盖像素反映可读尺寸，像素差仅证明两条路径输出不同。判断文字与轮廓必须看图。
