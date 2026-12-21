## ADDED Requirements

### Requirement: Resolve display profile before rendering

The engine hub demo SHALL use HD by default and reject invalid dimensions, unknown profiles, and unsafe products before allocating image memory.

#### Scenario: Default demo
- **WHEN** no resolution flags are present
- **THEN** the demo uses a 1280 by 720 output

#### Scenario: Preview allocation
- **WHEN** the caller requests a 4K plan
- **THEN** the hub reports dimensions and buffer payload sizes without creating the output directory

#### Scenario: Invalid dimensions
- **WHEN** dimensions exceed the canvas limit
- **THEN** the command fails explicitly without allocating the image

### Requirement: Bounded software capture

The software renderer SHALL support perspective capture in horizontal bands using the full projection.

#### Scenario: Shadowed scene
- **WHEN** a band is rendered for a valid output interval
- **THEN** its colors and depth correspond to the same full-frame rows

#### Scenario: Excessive post-processing budget
- **WHEN** the full post-processing frame exceeds its allocation budget
- **THEN** the renderer rejects the request before creating the output
