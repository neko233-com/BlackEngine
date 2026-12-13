## ADDED Requirements

### Requirement: Stable Game control geometry
The editor SHALL keep the Game toolbar within its pane across supported widths and show only controls with real actions.
#### Scenario: Default workspace
- **WHEN** the Game pane is at least 820 pixels wide
- **THEN** the left area identifies the active view and the single display, the scale shows a multiplier, and play focus precedes the right-aligned audio, keyboard, stats and gizmo strip
#### Scenario: Preview actions
- **WHEN** the stopped camera preview offers view options
- **THEN** the view picker and the gizmo arrow offer the same camera actions without directly changing the view or documents
#### Scenario: Narrow split
- **WHEN** the user resizes the pane from 552 pixels to the full window width
- **THEN** the aspect, slider, scale readout, focus and tools stay actionable without overlap

### Requirement: Preview statistics
The stopped Game view SHALL overlay statistics without resizing the camera, obscuring the error strip or claiming measured player FPS.
#### Scenario: Inspect a static 3D preview
- **WHEN** the user activates Stats
- **THEN** the overlay reports the rendered preview dimensions and counts for active mesh submissions, with collapsible sections, and the runtime-only frame rate is unavailable
#### Scenario: Native child player
- **WHEN** a player HWND is attached
- **THEN** its existing statistics strip remains outside the child client
