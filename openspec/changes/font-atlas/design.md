## Context

字体由离线烘焙工具产出，运行时不得依赖系统字体、平台文本 API 或下载。

## Goals / Non-Goals

加载 UTF-8 BEF1，按 Unicode 标量逐字排版、换行、回退，支持软件 RGB 覆盖率混合和纹理几何。非复杂文字塑形、双向布局或 SDF 渲染。

## Decisions

字形按标量顺序映射；编码行保持小写十六进制，按需解码。排版原点为行左上角，测量依据 advance 与 lineHeight。GPU UV 按纹理左上角归一化；CPU 使用 image.blend。

## Risks / Trade-offs

应按常用语料离线子集化，未烘焙字符使用问号。调用方限制原始文件大小并负责签名、字体许可及 GPU 生命周期。
