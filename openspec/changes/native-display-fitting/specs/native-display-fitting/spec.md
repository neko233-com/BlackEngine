## ADDED Requirements

### Requirement: Fitted desktop clients
The two character scenes SHALL start within the available desktop and use the current drawable size.

#### Scenario: Dense screen
- **WHEN** a window point spans more than one pixel
- **THEN** viewport and color targets match the measured drawable and pointing stays aligned

#### Scenario: Smaller work area
- **WHEN** the work area is smaller than a Full HD client
- **THEN** the initial window fits the work area including title and margins

#### Scenario: Resizing
- **WHEN** the user changes the window size or pixel scale
- **THEN** the next frame uses matching targets and the same animation state

### Requirement: Selectable render density
The player SHALL offer 1×, 2× and 3× scene pixels per logical window point, starting at 2× unless explicitly configured.

#### Scenario: Quality change
- **WHEN** the player changes resolution through the HUD or shortcut
- **THEN** the 3D attachments resize while the outer window, physical output, UI scale, camera and simulation remain unchanged
