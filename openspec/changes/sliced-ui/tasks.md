## 1. UI nine-slice geometry

- [x] 1.1 Implement and document the contract
- [x] 1.2 Validate native behavior and failure cases
- [x] 1.3 Draw the existing geometry with sampling, opacity, clipping and reproducible framebuffer checks.

## 验证（2026-12-12，Windows x64）

见 docs/sprite-draw.md。使用同级 Wang release CLI，分别执行 wang test <文件> -j 1 及追加 --native。tests/slice.test.wang 各 3/3（边角、裁切、非法尺寸与编码），tests/sprite_draw.test.wang 各 4/4（采样透明度、裁切相位、中心留空与非法输入）。仅软件帧缓冲。
