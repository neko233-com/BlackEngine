## ADDED Requirements

### Requirement: Illustrated hand at native target resolution
The native hand sample SHALL draw all eight distinct illustrated cards with time-varying effects and a portrait HD default, independent of window constraints.

#### Scenario: Lower display height
- **WHEN** a host limits the client height below 1280
- **THEN** the sample renders at 720 by 1280 or the explicitly selected 2160 by 3840 and presents to the fitted input rectangle

#### Scenario: Card inspection
- **WHEN** the gallery advances between two instants on each card
- **THEN** the illustrated face of each card changes while the card and composition remain stationary

#### Scenario: Incompatible art
- **WHEN** a scene name, cost or power differs from its corresponding painted label
- **THEN** the example rejects the deal before showing incorrect stats

### Requirement: Reproducible play
The integrated sample SHALL keep simulation independent of the visual clock.

#### Scenario: Drag and reset
- **WHEN** the middle card is grabbed and cancelled at a fixed rendering time
- **THEN** the initial frame is restored and energy remains three

#### Scenario: Valid release
- **WHEN** the middle card is released into the middle lane
- **THEN** its original ID is retained, energy drops to one and the hand reflows
