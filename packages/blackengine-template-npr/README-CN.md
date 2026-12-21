# BlackEngine-template-NPR

BlackEngine 官方二次元 / NPR 渲染模板项目（自包含纯 Wang 软光线追踪，cel 渲染）。
Official BlackEngine anime/NPR rendering template (self-contained Wang software ray tracer with cel shading).

## 快速开始 / Quick Start

```bash
wang run src/main.wang
# 输出： build/shots/npr-yaw-a.png, build/shots/npr-yaw-b.png
```

默认场景 `src/resources/default-scene.txt`：`palette 0`（anime-sky，4 级色阶）。

## 管线 / Pipeline

- 解析式 ray-sphere / ray-plane 最近命中
- Toon ramp：3 级（fantasy-forest）或 4 级（anime-sky）漫反射色阶
- 冷色阴影叠加、Fresnel Rim 阈值光、阶梯式高光、自发光
- 天穹渐变 + 确定性星点、棋盘格地面
- 屏幕空间轮廓线：对象 ID 缓冲的剪影边界描边（球体 vs 天空/地面/球体）
- PNG 落盘 + ShotCheck 校验；同场景双跑 hash 一致，换机位/换调色板 hash 不同

## 目录 / Layout

```
src/
  NprScene.wang   scene model + palette + .txt parser/validator
  NprRender.wang  cel renderer + outline pass
  NprDemo.wang    demo wiring + PNG shots
  Resources.wang  manifest/scene validation
  Frame/Png/ImageIo/ShotCheck/Bits/Wmath.wang   local raster & PNG helpers
  resources/
    manifest.json
    default-scene.txt
    fixture-scene.txt
tests/
  NprTemplate.test.wang  band/palette/render/parser tests
  Resources.test.wang    manifest/resource validation
  Fixture.test.wang      tests/resources/sample-scene.txt fixture
  resources/sample-scene.txt
```

## 测试 / Tests

```bash
wang test tests/NprTemplate.test.wang
wang test --native tests/NprTemplate.test.wang
wang test tests/Resources.test.wang
wang test --native tests/Resources.test.wang
wang test tests/Fixture.test.wang
wang test --native tests/Fixture.test.wang
```

## 依赖 / Dependencies

仅 `Resources.wang` 使用 `wjson` (`https://github.com/neko233-com/wang-json`, tag `v0.1.0`) 做 JSON 校验；渲染代码自包含。

License: MIT
