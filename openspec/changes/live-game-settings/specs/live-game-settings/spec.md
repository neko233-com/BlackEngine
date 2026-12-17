## ADDED Requirements
### Requirement: Atomic game settings
A game project MUST sign gameplay speed and its default group in a single BE4 catalog. Readers SHALL apply both to the existing session together with the verified assets.
#### Scenario: Speed only
- **WHEN** only game.settings.json speed changes to a supported integer
- **THEN** zero asset chunks change, the next unpaused tick uses the new multiplier and the session retains prior progress
#### Scenario: Automatic versus pinned appearance
- **WHEN** the palette changes while live
- **THEN** clients following the published group swap its dependency closure and clients using an explicit selector keep that selection
#### Scenario: Failed or interrupted release
- **WHEN** a header is malformed, untrusted or its closure cannot be verified
- **THEN** do not advance speed, resources or accepted version and allow a subsequent valid update
#### Scenario: Cold launch
- **WHEN** the game restores a verified catalog offline
- **THEN** restore its speed before gameplay, or the compiled default for a catalog without tuning, without restoring transient session state
