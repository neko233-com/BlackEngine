## ADDED Requirements
### Requirement: Native Play frame capture
The editor SHALL use measured frames from its own active solo player, accept only consistent bounded records and preserve the last captured session on stop.
#### Scenario: Fresh and stale sessions
- **WHEN** a single Play session starts after an earlier one
- **THEN** reset the history, reject other PIDs and show no invented values while waiting for a valid frame
#### Scenario: Writer laps the reader
- **WHEN** more than a ring of frames elapses before polling
- **THEN** skip expired sequences and never show a partial frame
### Requirement: Performance dock
The dock SHALL expose frame times, five CPU phases, private memory when available and render submission detail for the selected frame.
#### Scenario: Inspect a slow frame
- **WHEN** a developer selects or steps to a frame
- **THEN** freeze editor history without pausing Play and allow returning to live capture
#### Scenario: Native render paths
- **WHEN** a sprite or mesh frame is inspected
- **THEN** show the matching backend, primary draw and any particle submission without calling CPU time GPU time
