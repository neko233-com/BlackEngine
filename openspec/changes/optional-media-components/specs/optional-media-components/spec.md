## ADDED Requirements

### Requirement: Reusable media components
The engine SHALL expose optional components without changing existing templates.

#### Scenario: Local text animation
- **WHEN** a user samples a tagged text at a given tick
- **THEN** the component exposes the reveal state and local effects for rendering and extension

#### Scenario: Masked camera view
- **WHEN** a frame is published for a second image
- **THEN** the destination can display it clipped to a circle or custom mask

#### Scenario: Video frame
- **WHEN** a supported local MP4 is decoded
- **THEN** a caller can access decoded pixels with timestamps and release decoder resources
