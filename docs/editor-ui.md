# EditorUI — declarative custom EditorWindow framework

Files owned by this lane: `src/editor/editor_ui.wang`, `tests/editor_ui.test.wang`, this doc.
`editor.wang`, `layout.wang`, `ui/**`, `input/actions.wang` and `interface-lock.md` are read-only here.

## Why

Goal: write a Unity-style custom EditorWindow in ~10 lines. Wang has no function
pointers or closures, so EditorUI uses **stable control ids + an explicit state
object** instead of callbacks. Everything is passed by parameter; no global
singleton (native AOT does not keep `let` globals holding objects across calls).

## The 10-line declaration

From `easiest_demo()` in `src/editor/editor_ui.wang`:

```wang
let ui = ui_new(320, 180);
var wins = windows_new();
let frame = image.image_new(320, 180);
let w = window_new_panel(1, "My EditorWindow", "Inspector");
windows_register(wins, w);
windows_show(wins, 1);
windows_focus(wins, 1);
ui_bind_panel(ui, wins, 1, "Inspector");
ui_set_window_rect(ui, wins, 1, new bmath.Rect { x: 20.0, y: 40.0, w: 180.0, h: 120.0 });
ui_set_hash(ui, true);
```

Then one frame is:

```wang
ui_input_pointer(ui, pointer);              // optional; hits last frame's rect cache
ui_input_key(ui, "tab");                    // optional; focus / activate / type
let s = begin_frame(ui, wins, frame, dt);   // resize + z-sort + batch_begin
ui_button(ui, wins, 1, ui_id(1, 2), "Play", window_slot(wins, 1, 70.0, 18.0));
ui_int_slider(ui, wins, 1, ui_id(1, 4), 0, 10, window_slot(wins, 1, 100.0, 16.0), count_state);
let e = end_frame(ui, frame);               // one batch_flush -> frame
```

`window_slot` / `window_slot_row` advance a per-window cursor reset every frame,
so declaring a panel is just a sequence of control calls. Controls can also take
an explicit `bmath.Rect` when pixel placement is wanted.

## Public API (frozen for this lane)

```
EditorUI, EditorWindow, WindowSet, UiFrameStats
BoolState, IntState, FloatState, TextState, SelectState, DemoState, DemoStats

ui_new(w,h) -> EditorUI
windows_new() -> WindowSet
window_new(id,title) / window_new_panel(id,title,panel) -> EditorWindow
windows_register/show/hide/focus/close(wins, id) -> bool
windows_find/count/at, windows_at
ui_bind_panel(ui,wins,id,panel) / ui_set_window_rect(ui,wins,id,rect) -> bool
window_slot(wins,wid,w,h) / window_slot_row(wins,wid,w,h) -> Rect
ui_id(wid,local) -> int64

ui_input_pointer(ui, event.Pointer)       // dispatch over cached rects
ui_input_event(ui, event.UiEvent)         // accept an external event verbatim
ui_input_key(ui, key)                     // tab/enter/space/backspace/arrows/ASCII
ui_set_hash(ui,bool) / ui_event_kind(ui,id) / ui_focused(ui) -> int64

begin_frame(ui,wins,frame,dt) -> UiFrameStats
end_frame(ui,frame) -> UiFrameStats

ui_label / ui_separator / ui_progress
ui_button(...) -> bool                    // clicked
ui_toggle / ui_foldout (..., BoolState) -> bool
ui_int_slider (..., IntState) -> bool
ui_float_slider(..., FloatState) -> bool
ui_text_field(..., TextState) -> bool
ui_list(..., SelectState) -> bool

easiest_demo() / easiest_demo_sized(w,h) -> DemoState
demo_declare(ds)
run_demo(path) / run_demo_sized(path,w,h) -> DemoStats
```

Control functions write their result into the explicit `*State` object **and**
return `true` when the value changed. Buttons return `clicked` directly.

## Design facts

- **Explicit context**: `EditorUI` holds scratch — `batch.BatchBuilder` (reused),
  `rect_ids`/`rects` (previous-frame layout cache for hit testing), `declared`
  (this frame's control ids), `order` (z-sorted window indices), a `PanelLayout`,
  focus/event/pointer scalars and counters. Lists are `clear()`ed and refilled,
  never reallocated per steady frame.
- **Resize**: `begin_frame` compares `frame.w/h` with the cached size. On change
  it rebuilds `layout.PanelLayout`, clears the hit-test cache and rebinds
  panel-bound windows. `rebuilds` in stats counts these events.
- **Hit testing**: `event.dispatch(pointer, rect_ids, rects)` is called from
  `ui_input_pointer` against the **previous frame's** cached rects. Stable ids
  keep this valid; no event is generated for a control that was not declared on
  the preceding frame. Declare controls back-to-front in z order so the topmost
  window wins (dispatch walks the list in reverse).
- **z order**: `windows_register` assigns increasing `z`; `windows_focus`
  promotes to a fresh top `z`. `begin_frame` selection-sorts visible windows by
  `z` ascending and feeds their background quads first. Deterministic; ties
  never occur because `z` is monotonic.
- **layout.wang read-only**: `ui_bind_panel` copies `layout.layout_panel(...)`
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
  counted as rejected; pointer drags clamp `t` to `[0,1]` via `bmath.clampf`.

## Verification (local only, no CI)

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\editor\editor_ui.wang
& $w test tests\editor_ui.test.wang -j 1
& $w test tests\editor_ui.test.wang -j 1 --native
```

`run_demo_sized` exists so the interpreter suite can prove determinism on a
48x32 frame: `image.frame_hash` is linear in RGB bytes and the default 320x180
demo costs minutes under the interpreter (~0.33 M ops/s). The default
`run_demo()` / `easiest_demo()` keep the showcase size.

Test coverage: registration/dedup + unknown-op rejection, button hit/click
(pointer + external UiEvent), slider clamp/nudge/reversed-range rejection,
text ASCII subset + backspace + rejection, z-order promotion + hidden skip +
topmost click, resize rebuild + cache clear, double-run `image.frame_hash`
equality, out-of-range input rejection. Each test prints a one-line evidence
string.

## Measured results (2026-12-11, this machine)

| Command | Result |
|---|---|
| `& $w check src\editor\editor_ui.wang` | `ok: 10 module(s), 218 function(s), 29 struct(s)` |
| `& $w test tests\editor_ui.test.wang -j 1` | `9 passed, 0 failed, 9 total` (double hash 4.9 s) |
| `& $w test tests\editor_ui.test.wang -j 1 --native` | `9 passed, 0 failed, 0 unsupported, 1 file(s)` |
| `run_demo_sized(..., 48, 32)` frame hash | `-272553695604456` on **both** backends; `draws=1`, `controls=8`, `rejected=0` |
| `run_demo_sized(..., 320, 180)` PNG | `build/shots/editor_ui.png`, 173058 bytes, hash `5577937857193895` |

`未验证`: none for the listed features. `[blocked]`: none — all work uses
existing Wang modules only. The 320x180 PNG was produced by a temporary test
that was removed after capture; the retained suite stays small.