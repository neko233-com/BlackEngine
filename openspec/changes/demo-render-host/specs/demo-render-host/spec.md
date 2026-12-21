## ADDED Requirements

### Requirement: Standalone demo frame comparison

Each demo SHALL produce a baseline and an art review frame from the same explicit gameplay state without a graphics driver.

#### Scenario: macOS AOT render
- **WHEN** the user runs each compiled demo from its repository
- **THEN** the software renderer writes non-black PNGs and reports stable replay hashes without modifying tracked reference shots
