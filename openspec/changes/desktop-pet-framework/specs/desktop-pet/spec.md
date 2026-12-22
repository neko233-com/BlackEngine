## ADDED Requirements

### Requirement: Deterministic placement and interaction

The library SHALL advance at 60 logical ticks per second, clamp placement to a declared work area and separate click, drag and cancellation without consulting a host clock.

#### Scenario: A display disappears while dragging

- **WHEN** the captured pet's display is removed and a valid work area remains
- **THEN** reconciliation cancels capture, restores a visible placement and rejects the stale release

#### Scenario: The requested scale exceeds the work area

- **WHEN** a supported scale would exceed the available height
- **THEN** the pet uses its actual clamped size for centring and for its bottom anchor

#### Scenario: Inputs arrive after a stall

- **WHEN** one second elapses in a single advance
- **THEN** at most eight steps run and 52 skipped steps are recorded

### Requirement: Bounded opt-in presentation

The example SHALL open a window only on an explicit request, close after a bounded interval, provide manual exit and report unavailable desktop modes.

#### Scenario: A native Full HD proof is requested

- **WHEN** the Full HD proof renders
- **THEN** it checks a 1920 by 1080 back buffer with nonblack pixels and exits automatically

#### Scenario: The transparent preview is requested

- **WHEN** the macOS adapter is available and the desktop proof runs
- **THEN** it checks the floating borderless window, reads the mouse-ignore property both ways and requires opaque character pixels and a zero-alpha corner

#### Scenario: A desktop host is unavailable

- **WHEN** the transparent desktop mode is requested on an unsupported operating system
- **THEN** the program reports an error before opening a window

### Requirement: Explicit binary window shapes

The preview SHALL keep per-pixel alpha separate from binary window shapes. The Windows and X11 adapters SHALL limit their changes to the caller's preview window, retain the core's hit test and release capture on cancellation. Status and smoke commands MUST NOT create windows.

#### Scenario: Unsupported Linux session

- **WHEN** shaped mode is requested without an X11 display or in a Wayland session
- **THEN** the program reports the unsupported session before opening a window

#### Scenario: A silhouette crosses an empty background

- **WHEN** a tail and body occupy separated sections of a scan line
- **THEN** both runs remain visible while the gap is excluded from the native window

#### Scenario: Capture disappears

- **WHEN** the preview loses pointer capture during a drag
- **THEN** held state is cleared and a late release does not trigger a tap
