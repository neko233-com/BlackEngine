## ADDED Requirements

### Requirement: Visible native playback
The editor SHALL show launch progress until the native Game pane is ready and keep the real player visible after layout changes.

#### Scenario: Maximized Play
- **WHEN** a user triggers Play in a saved valid 3D gameplay template in the maximized editor
- **THEN** identify the launch stage, present an advancing owned native player, and report failures rather than leaving a blank pane

### Requirement: Readable hierarchy
The hierarchy SHALL show localized geometry or model identity and understandable placement rather than color swatches and A-number abbreviations.

#### Scenario: Inspect an object
- **WHEN** the user views a static or actor-bound hierarchy node
- **THEN** preserve its name, stable selection and search while indicating type and static or numbered binding without guessing gameplay

### Requirement: Distinct asset icons
Project SHALL use recognizable file type artwork in list and grid with compound suffix priority and real thumbnails when available.

#### Scenario: Browse mixed assets
- **WHEN** the folder includes a scene, prefab, JSON, FBX and other common game formats
- **THEN** distinguish these formats without requiring file execution or adding importer claims
