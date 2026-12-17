## Context
The UI is in physical pixels. On 1920 × 1080 monitors a maximized client can be shorter than 1080.

## Decisions
Cap restored client-area minimum to the monitor's work area less nonclient chrome. Leave maximization to Windows. Do not downscale controls. Keep small negative tests separate from acceptance. Export via the existing fixed pwsh task runner, never a user-supplied command. Build uses the selected session target; Play and Verify keep their Windows semantics. No project code on target selection.

## Risks
DevTools and device verification are external gates. Only the demo2d gameplay ABI is in scope.
