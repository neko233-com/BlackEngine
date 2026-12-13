## ADDED Requirements

### Requirement: Bounded perspective
The editor SHALL default to a natural perspective lens with vertical and horizontal fields no greater than 45 and 62 degrees respectively, provide a 30/42 degree telephoto option and preserve a classic height-times-1.12 option.

#### Scenario: Wide dock
- **WHEN** the Scene panel is widened while its height stays fixed
- **THEN** the natural and telephoto lenses constrain horizontal coverage, preserving pivot scale and alignment of projected points, rendered faces and ID picking

#### Scenario: Projection switching
- **WHEN** the author changes lenses in orthographic mode
- **THEN** orthographic framing remains unchanged and the selected lens takes effect upon switching to perspective

#### Scenario: Captured gesture
- **WHEN** a lens change is requested during a gesture
- **THEN** the active lens remains unchanged

### Requirement: Scene guide visibility
Grid and slot labels SHALL be visible by default and independently hideable.

#### Scenario: Clean geometry
- **WHEN** the author hides labels and grid
- **THEN** the label hit regions and grid disappear without disabling geometry picking or transform snapping
