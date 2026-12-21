## ADDED Requirements

### Requirement: Independent animated enchantments
Each of eight cards SHALL animate a distinct local-space overlay from the supplied clock without mutating the gameplay state.

#### Scenario: Draw a tilted card
- **WHEN** a card is drawn at a given size and tilt
- **THEN** its particles, glints and trails share the card transform and remain visually distinct across elements

#### Scenario: Revisit a timestamp
- **WHEN** the overlay is drawn at an earlier timestamp with identical inputs
- **THEN** it reproduces the same output without relying on a previous frame

#### Scenario: Art-anchored glints

- **WHEN** the Dawn and Dusk illustration sheets are displayed using the HandWindow crop rectangles
- **THEN** local highlights track the dragon eye and sun, raven eye, wave crest, fox eye, phoenix beak, ice spell, both forest eyes and lion crown while keeping costs and titles readable

### Requirement: Preserve the host context
The overlay SHALL restore caller OpenGL attributes and release its own resources.

#### Scenario: Release resources
- **WHEN** the host finishes the final pass and releases the overlay
- **THEN** no further texture or buffer access occurs and the host can continue drawing
