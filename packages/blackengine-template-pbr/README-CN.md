# BlackEngine-template-PBR

BlackEngine 官方 PBR 渲染模板项目（自包含纯 Wang 软光线追踪，无 GPU/FFI，可独立 `wang run`）。
Official BlackEngine PBR rendering template (self-contained Wang software ray tracer, no GPU/FFI).

## 快速开始 / Quick Start

```bash
wang run src/main.wang
# 输出： build/shots/pbr-yaw-a.png, build/shots/pbr-yaw-b.png
```

默认场景 `src/resources/default-scene.txt`：金属金球、电介质陶瓷球、自发光灯球 + 棋盘格地面，双方向光。

## 管线 / Pipeline

- 解析式 ray-sphere / ray-plane 最近命中
- Cook-Torrance：GGX + Smith + Schlick
- 金属/电介质 F0、半球环境光、自发光
- ACES tonemap、sRGB 编码、RGB8 帧缓冲
- 帧哈希确定性校验：同场景双跑 hash 一致，旋转机位 hash 不同
- PNG 落盘 + ShotCheck 头/解码校验

## 目录 / Layout

```
src/
  PbrScene.wang   scene model + .txt resource parser/validator
  PbrRender.wang  software PBR ray tracer
  PbrDemo.wang    demo wiring + PNG shots
  Resources.wang  manifest/scene validation
  Frame/Png/ImageIo/ShotCheck/Bits/Wmath.wang   local raster & PNG helpers
  resources/
    manifest.json
    default-scene.txt   default runtime scene
tests/
  PbrTemplate.test.wang  render/shading/parser tests
  Resources.test.wang    manifest/resource validation
  Fixture.test.wang      tests/resources/sample-scene.txt fixture
  resources/sample-scene.txt   separate fixture asset
```

## 测试 / Tests

```bash
wang test tests/PbrTemplate.test.wang
wang test --native tests/PbrTemplate.test.wang
wang test tests/Resources.test.wang
wang test --native tests/Resources.test.wang
wang test tests/Fixture.test.wang
wang test --native tests/Fixture.test.wang
```

## 依赖 / Dependencies

仅 `Resources.wang` 使用 `wjson` (`https://github.com/neko233-com/wang-json`, tag `v0.1.0`) 做 JSON 校验；渲染代码自包含。

License: MIT
