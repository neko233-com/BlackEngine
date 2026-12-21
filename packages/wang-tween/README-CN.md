# wang-tween

[English](README.md) | 简体中文

Wang 缓动函数、关键帧轨道与确定性补间推进。纯 Wang，运行时零依赖。

## 能力
- 缓动：`Linear`、`QuadIn/Out/InOut`、`CubicIn/Out/InOut`、`BackOut`、`BounceOut`，输入统一钳制到 [0,1]
- `Ease(name, t)`：`linear`、`quadIn`、`quadOut`、`quadInOut`、`cubicIn`、`cubicOut`、`cubicInOut`、`backOut`、`bounceOut`（未知名称退化为 linear）
- `Lerp(a, b, t)`、`NewTrack()`、`AddKey(track, time, value)`（按时间排序插入，同时间覆盖）、`KeyCount(track)`、`Sample(track, time, easing)`
- `NewTween(from, to, duration, delay, easing)`、`Step(tween, dt)`、`Reset(tween)`、`IsDone(tween)`；零/负时长立即完成，负 dt 忽略

## 测试
```bash
wang test tests/Tween.test.wang
wang test --native tests/Tween.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang
```

## 资源
- `src/resources/manifest.json`、`src/resources/default-easings.json`；`src/Resources.wang`：`ManifestJson`、`ValidateManifest`、`ValidateEasings`
- 测试夹具：`tests/resources/sample-tween.json`。
