## ADDED Requirements
### Requirement: Inspect a presented frame
The Performance Debugger SHALL associate optional GPU timings with the correct frame and support cumulative batch replay without advancing simulation.
#### Scenario: Delayed timestamp
- **WHEN** a GPU sample arrives after presentation
- **THEN** the sample identifies its source sequence, never a CPU substitute
#### Scenario: Step through a valid capture
- **WHEN** the operator selects clear, main, optional particles or present
- **THEN** the player shows the corresponding prefix of that frame without advancing the live stream
#### Scenario: Stale capture
- **WHEN** the requested frame is no longer usable
- **THEN** preview fails explicitly and normal playback can continue
