## ADDED Requirements

### Requirement: Stream authenticated assets
The packer SHALL compress each block before encryption when this saves space. The reader SHALL authenticate the directory and each requested block before decoding that block. An encrypted Wang snapshot SHALL be handed only to an explicitly configured host after verifying the envelope bounds and recipient policy.

#### Scenario: Seek in a large movie
- **WHEN** a consumer requests a half-open byte interval
- **THEN** only the directory, footer and intersecting blocks are requested and the stream emits exactly the interval

#### Scenario: Modified block
- **WHEN** the requested ciphertext fails authentication
- **THEN** no bytes from that block are emitted and no completed extraction is published

### Requirement: Texture levels
The cooker SHALL emit a full KTX mip chain from a single opaque input and reject unsupported alpha. Sprite level selection SHALL preserve atlas boundaries and avoid per-frame pyramid construction.

#### Scenario: Oblique viewport with a cropped sprite
- **WHEN** the sprite occupies fewer screen pixels
- **THEN** level selection uses the projected dimensions before clipping and excludes adjacent atlas cells

### Requirement: Graphics selection
Web SHALL try WebGPU before WebGL2 by default. An eligible iOS app SHALL prefer native Metal and use its local Web player only when Metal initialization is unavailable.

#### Scenario: Signed project
- **WHEN** an iOS project uses signed updates
- **THEN** a required Web fallback fails staging and automatic mode retains the native feed

### Requirement: Workspace editing
The editor SHALL retain a single Console buffer while floating and apply component order to the current Inspector window.

#### Scenario: Dock into another group
- **WHEN** the user chooses a valid group in the floating Console
- **THEN** the existing tab moves to that group and layout undo restores its previous group
