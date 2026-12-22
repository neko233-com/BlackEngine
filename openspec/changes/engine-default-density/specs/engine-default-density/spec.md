## ADDED Requirements

### Requirement: Default density
The engine SHALL select two render pixels per logical unit when no scale or preset is specified.

#### Scenario: Default software demo
- **WHEN** the demo is planned without a resolution or scale
- **THEN** the plan uses HD at 200 percent, giving 2560 by 1440 pixels

#### Scenario: User override
- **WHEN** a scene explicitly selects 1× or 3× or the demo requests an explicit resolution
- **THEN** that selection takes precedence over the implicit 2× default

#### Scenario: Post-processing
- **WHEN** the implicit profile enables post-processing
- **THEN** the line-based blur reproduces the reference pixel values within the existing memory budget
