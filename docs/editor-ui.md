# EditorUI — declarative custom EditorWindow framework

Files owned by this lane: `src/editor/EditorUi.wang`, `tests/EditorUi.test.wang`, this doc.
`Editor.wang`, `Layout.wang`, `ui/**`, `input/Actions.wang` and `interface-lock.md` are read-only here.

## Why

Goal: write a Unity-style custom EditorWindow in ~10 lines. Wang has no function
pointers or closures, so EditorUI uses **stable control ids + an explicit state
object** instead of callbacks. Everything is passed by parameter; no global
singleton (native AOT does not keep `const` globals holding objects across calls).

## The 10-line declaration

From `EasiestDemo()` in `src/editor/EditorUi.wang`:

```wang
const ui = UiNew(320, 180);
var wins = WindowsNew();
const frame = image.ImageNew(320, 180);
const w = WindowNewPanel(1, "My EditorWindow", "Inspector");
WindowsRegister(wins, w);
WindowsShow(wins, 1);
WindowsFocus(wins, 1);
UiBindPanel(ui, wins, 1, "Inspector");
UiSetWindowRect(ui, wins, 1, new bmath.Rect { x: 20.0, y: 40.0, w: 180.0, h: 120.0 });
UiSetHash(ui, true);
```

Then one frame is:

```wang
UiInputPointer(ui, pointer);              // optional; hits last frame's rect cache
UiInputKey(ui, "tab");                    // optional; focus / activate / type
const s = BeginFrame(ui, wins, frame, dt);   // resize + z-sort + batch_begin
UiButton(ui, wins, 1, UiId(1, 2), "Play", WindowSlot(wins, 1, 70.0, 18.0));
UiIntSlider(ui, wins, 1, UiId(1, 4), 0, 10, WindowSlot(wins, 1, 100.0, 16.0), count_state);
const e = EndFrame(ui, frame);               // one batch_flush -> frame
```

`WindowSlot` / `WindowSlotRow` advance a per-window cursor reset every frame,
so declaring a panel is just a sequence of control calls. Controls can also take
an explicit `bmath.Rect` when pixel placement is wanted.

## Public API (frozen for this lane)

```
EditorUI, EditorWindow, WindowSet, UiFrameStats
BoolState, IntState, FloatState, TextState, SelectState, DemoState, DemoStats

UiNew(w,h) -> EditorUI
WindowsNew() -> WindowSet
WindowNew(id,title) / WindowNewPanel(id,title,panel) -> EditorWindow
WindowsRegister(wins, w) / WindowsShow(wins, id) / WindowsHide(wins, id) -> bool
WindowsFocus(wins, id) / WindowsClose(wins, id) -> bool
WindowsFind(wins, id) / WindowsCount(wins) -> int64
WindowsAt(wins, i) -> EditorWindow
UiBindPanel(ui,wins,id,panel) / UiSetWindowRect(ui,wins,id,rect) -> bool
WindowSlot(wins,wid,w,h) / WindowSlotRow(wins,wid,w,h) -> Rect
UiId(wid,local) -> int64

UiInputPointer(ui, event.Pointer)       // dispatch over cached rects
UiInputEvent(ui, event.UiEvent)         // accept an external event verbatim
UiInputKey(ui, key)                     // tab/enter/space/backspace/arrows/ASCII
UiSetHash(ui, enabled)
UiEventKind(ui, id) -> string
UiFocused(ui) -> int64

BeginFrame(ui,wins,frame,dt) -> UiFrameStats
EndFrame(ui,frame) -> UiFrameStats

UiLabel / UiSeparator / UiProgress
UiButton(...) -> bool                    // clicked
UiToggle / UiFoldout (..., BoolState) -> bool
UiIntSlider (..., IntState) -> bool
UiFloatSlider(..., FloatState) -> bool
UiTextField(..., TextState) -> bool
UiList(..., SelectState) -> bool

EasiestDemo() / EasiestDemoSized(w,h) -> DemoState
DemoDeclare(ds)
RunDemo(path) / RunDemoSized(path,w,h) -> DemoStats
```

Control functions write their result into the explicit `*State` object **and**
return `true` when the value changed. Buttons return `clicked` directly.

## Design facts

- **Explicit context**: `EditorUI` holds scratch — `batch.BatchBuilder` (reused),
  `rect_ids`/`rects` (previous-frame layout cache for hit testing), `declared`
  (this frame's control ids), `order` (z-sorted window indices), a `PanelLayout`,
  focus/event/pointer scalars and counters. Lists are cleared with `Clear()` and refilled,
  never reallocated per steady frame.
- **Resize**: `BeginFrame` compares `frame.w/h` with the cached size. On change
  it rebuilds `layout.PanelLayout`, clears the hit-test cache and rebinds
  panel-bound windows. `rebuilds` in stats counts these events.
- **Hit testing**: `event.Dispatch(pointer, rect_ids, rects)` is called from
  `UiInputPointer` against the **previous frame's** cached rects. Stable ids
  keep this valid; no event is generated for a control that was not declared on
  the preceding frame. Declare controls back-to-front in z order so the topmost
  window wins (dispatch walks the list in reverse).
- **z order**: `WindowsRegister` assigns increasing `z`; `WindowsFocus`
  promotes to a fresh top `z`. `BeginFrame` selection-sorts visible windows by
  `z` ascending and feeds their background quads first. Deterministic; ties
  never occur because `z` is monotonic.
- **Layout.wang read-only**: `UiBindPanel` copies `layout.LayoutPanel(...)`
  into the window rect. No `layout_*` mutator is called; panel rects are never
  written by EditorUI.
- **Events**: `event.UiEvent` is consumed read-only. Supported kinds:
  `hover`, `press`, `release`, `click`, `drag`, `none`. Any other kind is
  rejected (`rejected += 1`, `last_error = "unsupported event kind: ..."`).
- **Keyboard**: `tab` cycles focus in declaration order; `enter`/`space`
  synthesizes a click on the focused id; `up/down/left/right` (and `arrow_*`
  aliases) nudge sliders, toggles and list selection; `backspace` deletes the
  last text-field char; single printable ASCII (32..126) types into the focused
  text field. Unsupported keys, non-ASCII chars and overflow is **rejected
  explicitly** — never silently downgraded.
- **ASCII subset**: printable 32..126 only (the built-in 5x7 font's coverage),
  capped by `max_len`; the text field writes the updated string into
  `TextState.text`.
- **Sliders**: values clamp to `[lo,hi]`; a reversed range is swapped and
  counted as rejected; pointer drags clamp `t` to `[0,1]` via `bmath.Clampf`.

## Verification (local only, no CI)

```powershell
. ./tools/wang.ps1
$w = Get-Wang
& $w check src\editor\EditorUi.wang
& $w test tests\EditorUi.test.wang -j 1
& $w test tests\EditorUi.test.wang -j 1 --native
```

`RunDemoSized` exists so the interpreter suite can prove determinism on a
48x32 frame: `image.FrameHash` is linear in RGB bytes and the default 320x180
demo costs minutes under the interpreter (~0.33 M ops/s). The default
`RunDemo()` / `EasiestDemo()` keep the showcase size.

Test coverage: registration/dedup + unknown-op rejection, button hit/click
(pointer + external UiEvent), slider clamp/nudge/reversed-range rejection,
text ASCII subset + backspace + rejection, z-order promotion + hidden skip +
topmost click, resize rebuild + cache clear, double-run `image.FrameHash`
equality, out-of-range input rejection. Each test prints a one-line evidence
string.

## Measured results (2026-12-11, this machine)

| Command | Result |
|---|---|
| `& $w check src\editor\EditorUi.wang` | `ok: 10 module(s), 218 function(s), 29 struct(s)` |
| `& $w test tests\EditorUi.test.wang -j 1` | `9 passed, 0 failed, 9 total` (double hash 4.9 s) |
| `& $w test tests\EditorUi.test.wang -j 1 --native` | `9 passed, 0 failed, 0 unsupported, 1 file(s)` |
| `run_demo_sized(..., 48, 32)` frame hash | `-272553695604456` on **both** backends; `draws=1`, `controls=8`, `rejected=0` |
| `run_demo_sized(..., 320, 180)` PNG | `build/shots/editor_ui.png`, 173058 bytes, hash `5577937857193895` |

`未验证`: none for the listed features. `[blocked]`: none — all work uses
existing Wang modules only. The 320x180 PNG was produced by a temporary test
that was removed after capture; the retained suite stays small.