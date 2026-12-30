# BlackEngine-TouchFramework

English | [简体中文](README-CN.md)

A deterministic multi-touch gesture framework in pure Wang for BlackEngine's unified input model across iOS, Android, Windows, Web, WeChat Mini Game, and Douyin Mini Game. Its design references Unity's EasyTouch, Lean Touch, and Input System EnhancedTouch, but removes MonoBehaviour, physics raycasts, and implicit clock dependencies: the host feeds every input event, which makes replay, testing, and cross-platform behavior consistent.

## Features

- **Single-finger gestures**: Tap, Double Tap, Long Press, 8-way Swipe, Drag (`dragBegin` / `drag` / `dragEnd`).
- **Multi-touch gestures**: Pinch (`scale`, `scaleDelta`), Rotate (cumulative angle and frame delta).
- **Hit areas**: `HitArea` with priority, enable/consume toggles, and `exclusive` mode; exclusive areas suppress global gestures and can be filtered to joysticks by area.
- **Virtual joysticks**: fixed and floating (origin at touch-down point) modes, dead-zone remapping, radius clamping, angle/vector output, and per-`area` isolation for multiple joysticks.
- **Event model**: poll via `Drain()` or implement `Listener` (`OnGesture` / `OnTouch`); synchronous, ordered, no hidden allocations.
- **Deterministic**: no system clock, threads, or hash-order dependencies; identical input streams and timestamps produce identical event sequences.
- **Zero host binding**: pure Wang package; runs on VM, native, and AOT.

## Feature Comparison

| Capability | EasyTouch | Lean Touch | EnhancedTouch | This framework |
| --- | --- | --- | --- | --- |
| Tap / Double Tap / Long Press | ✓ | ✓ | Custom | ✓ |
| 8-way Swipe | ✓ | Extension | Custom | ✓ |
| Drag lifecycle | ✓ | ✓ | Custom | ✓ |
| Pinch / Rotate | ✓ | ✓ | Custom | ✓ |
| Hit area priority / exclusive swallow | ✓ | Partial | No | ✓ |
| Fixed + floating virtual joystick | ✓ | Partial | No | ✓ |
| Deterministic offline replay/unit tests | ✗ | Partial | Partial | ✓ |
| Pure Wang, zero cross-platform binding | ✗ | ✗ | ✗ | ✓ |

## Usage

Add `wang.toml` as a dependency or include `src/Lib.wang` directly:

```wang
import "path/to/BlackEngine-TouchFramework/src/Lib.wang" as TouchFramework;

const s = TouchFramework.New(TouchFramework.DefaultConfig());
const moveArea = TouchFramework.Area("move", 0.0, 900.0, 450.0, 1624.0 - 900.0, 0);
TouchFramework.AddArea(s, moveArea);

const stick = TouchFramework.FixedJoystick("moveStick", 180.0, 1250.0, 140.0);
TouchFramework.JoystickSetArea(stick, "move");

// Per frame: host feeds raw touch points
TouchFramework.Begin(s, id, x, y, pressure, timeMs);
TouchFramework.Move(s, id, x, y, pressure, timeMs);
TouchFramework.End(s, id, x, y, pressure, timeMs);
TouchFramework.Update(s, timeMs);          // Long Press fires even without movement
TouchFramework.JoystickUpdate(stick, s);   // Read stick.x / stick.y / stick.magnitude / stick.angle

const events = TouchFramework.Drain(s);      // tap / swipe / pinch / rotate / ...
TouchFramework.EndFrame(s);                // Remove Ended/Canceled touches
```

## Event Types

`touchDown`, `touchUp`, `touchCancel`, `tap`, `doubleTap`, `longPress`, `swipe`, `dragBegin`, `drag`, `dragEnd`, `pinchBegin`, `pinch`, `pinchEnd`, `rotate`.

Gesture events carry `id`, position, start point, displacement, distance, speed, angle, direction, `area`, and timestamp; Pinch/Rotate additionally carry `scale`, `scaleDelta`, `rotation`, and `rotationDelta`.

## Tests

```bash
wang test tests/TouchFramework.test.wang
wang test --native tests/TouchFramework.test.wang
```

8 test groups cover Tap/Double Tap, Long Press, 8-way Swipe, Drag, Pinch/Rotate, hit area priority/exclusivity, fixed/floating joysticks, cancel, and reset. Historical VM/native receipts each passed 8/8. Current independent synthetic qualification: official Wang 1.0.11 Linux x64 (scoped experimental), CWANG=0. Source commit `0531708d406f8cc05a6fc1bc2098371fce5cb783`, tree `9e21ca9f80217bde3049508612bdfe7d70b61231`; [run 52766028379](https://github.com/neko233-com/BlackEngine/actions/runs/52766028379), exact evidence archive 16,979 bytes, SHA256 `7506539fc63070ff3af65e47f9c1f32e9d9ccf2b0efd36549cb1b4a0df104d36`. Strict ownership 0 diagnostics, all 8/8 Source, WBC and native, no failures/unsupported; no physical touch or other target claim.

## Layout

- `src/Lib.wang`: core implementation.
- `tests/TouchFramework.test.wang`: behavioral tests.
- `wang.toml`: Wang package metadata.

## License

MIT
