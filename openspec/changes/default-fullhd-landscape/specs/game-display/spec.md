## ADDED Requirements

### Requirement: Full HD game defaults

The engine SHALL use 1920×1080 landscape by default when creating a game and rendering its template previews.

#### Scenario: Fresh template

- **WHEN** a developer creates a standard 2D or 3D project without a size override
- **THEN** the settings and native replay both use 1920×1080 pixels

#### Scenario: Explicit size

- **WHEN** a player specifies a supported output size
- **THEN** the host preserves that choice and maps the game view to it
