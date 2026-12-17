## ADDED Requirements

### Requirement: Capture a presented player
The WGL platform host SHALL answer client print requests using actual GPU pixels from the requested player without reading the desktop or creating an artificial image.

#### Scenario: Docked window
- **WHEN** the Editor requests an embedded player's printed client area
- **THEN** the visible game is readable at its client size, including after hiding, returning and restarting one player

#### Scenario: No request
- **WHEN** normal interactive rendering continues
- **THEN** no per-frame readback or CPU image copy is added

#### Scenario: Unsupported capture
- **WHEN** the target, drawable or GL state is invalid
- **THEN** decline the transfer without corrupting renderer state or substituting fake pixels
