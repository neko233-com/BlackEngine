## ADDED Requirements

### Requirement: Offline frame replay
The tool SHALL read bounded drawing records and rasterize them in order on a private memory canvas without opening a window or executing project code.

#### Scenario: Inspect the layout
- **WHEN** a frame contains clipped primitives and bilingual labels
- **THEN** the PNG retains the requested width and height, client positions, opaque label backgrounds and clipping, using the bundled private font family

#### Scenario: Malformed input
- **WHEN** the stream contains an unsupported command or invalid dimension
- **THEN** report failure without writing a successful frame or replacing any existing output
