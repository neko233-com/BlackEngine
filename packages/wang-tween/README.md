# wang-tween

English | [简体中文](README-CN.md)

Easing functions, keyframe tracks and deterministic tween stepping for Wang. Pure Wang, no runtime dependencies.

## Features
- Easings: `Linear`, `QuadIn/Out/InOut`, `CubicIn/Out/InOut`, `BackOut`, `BounceOut`; all clamp input to [0,1]
- `Ease(name, t)` with names `linear`, `quadIn`, `quadOut`, `quadInOut`, `cubicIn`, `cubicOut`, `cubicInOut`, `backOut`, `bounceOut` (unknown falls back to linear)
- `Lerp(a, b, t)`, `NewTrack()`, `AddKey(track, time, value)` (sorted insert, same-time replace), `KeyCount(track)`, `Sample(track, time, easing)`
- `NewTween(from, to, duration, delay, easing)`, `Step(tween, dt)`, `Reset(tween)`, `IsDone(tween)`; zero/negative duration finishes immediately, negative dt is ignored

## Test
```bash
wang test tests/Tween.test.wang
wang test --native tests/Tween.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang
```

## Resources
- `src/resources/manifest.json`, `src/resources/default-easings.json`; `src/Resources.wang`: `ManifestJson`, `ValidateManifest`, `ValidateEasings`
- Test fixture: `tests/resources/sample-tween.json`.
