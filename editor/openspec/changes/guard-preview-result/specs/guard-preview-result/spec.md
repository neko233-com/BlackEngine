## ADDED Requirements

### Requirement: Preview content guard

The editor MUST advertise `expectNext` and reject a supplied `--expect-next` if the complete candidate differs. Both the normal patch and the batch patch MUST compare before changing history or disk.

#### Scenario: A device definition changes

- **WHEN** a phone preset changes from 900×1600 to 1080×1920 while the original game revision remains current
- **THEN** a patch carrying the old preview hash exits with code 3, preserving the settings bytes and modification time
- **AND** a new preview may be applied with the new result hash

#### Scenario: Several fields on a single node

- **WHEN** the final local position and scale are legal in either order
- **THEN** both field orders and the equivalent single-item batch yield the same candidate

#### Scenario: A no-op carries a different result

- **WHEN** a patch already matches the source but requests a different output digest
- **THEN** the command refuses the mismatch without a write

#### Scenario: Model moves under an East Asian name

- **WHEN** an existing GLB and its metadata move to `模型/海岸 01.glb`
- **THEN** the editor can validate the new direct path and the original GUID and still rejects unsafe path segments
