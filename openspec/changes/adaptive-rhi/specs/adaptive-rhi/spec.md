## ADDED Requirements
### Requirement: Select fixed owners at startup
Hosts SHALL keep Web serial and permit independent submission only on capable native profiles.
#### Scenario: Browser
- **WHEN** a browser reports eight cores
- **THEN** the scheduler uses one lane and no background threads
#### Scenario: Split Metal
- **WHEN** a split host submits a frame and begins shutdown
- **THEN** accepted submissions drain in order and frame slots remain unavailable until GPU completion
