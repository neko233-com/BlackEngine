Viewport resolves safe margins and panel placement when dimensions or external insets change. The same mode decision reserves space for headings and places the status bar. Canvas centers remain fractional for navigation. EventSystem caches integer origins and sizes for both drawing and hit testing, excluding the shadow from the active card.

EventSystem uses back-to-front dispatch with one pointer owner. A second finger cannot finish or steal a drag. Explicit target validation precedes each transaction. The window cancels capture on focus or viewport changes and clears drag sampling after mouse-up. Both Enter keys share a held-key gate. A focus transition establishes a fresh baseline before accepting a new press.

The standalone probe queues local AppKit events against its own window number, opens a second window during capture and checks the final pixels after returning focus. Physical device validation remains separate from replay.

The first press owns the gesture until cancellation or release. Repeated presses cannot retarget the purchase. The front-window check and physical held-key sample live in examples/input so that HandCanvas does not allocate combat bindings. Test-only event posting remains outside the default entry.

The optional 4K probe requests a 3840×2160 content area on its own NSWindow. AppKit can constrain the initial frame to the desktop. In that case set the minimum content size and resize that window, then check the dimensions returned by the host and all four drawable corners. No display settings change. The window may extend beyond the desktop.

Inspection keeps the item ID until dismissal and leaves the board selection in place. The window samples held keys even while the modal consumes input. A dedicated shader uses a six-second presentation clock, fixed atlas coordinates and local masks. The safe-area layout caps the square painting at twice its 625-pixel source size. The probe compares a subject patch, a stationary patch, the surrounding frame and the restored board separately.
