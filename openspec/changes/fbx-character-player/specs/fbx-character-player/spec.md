## ADDED Requirements

### Requirement: Data-only character input
The asset library SHALL read the supported binary FBX subset, keep 64-bit identities intact and reject invalid node ranges and invalid compressed array data.

#### Scenario: Mesh and rig linkage
- **WHEN** a valid model contains skinned meshes, UV seams, material slots and rigid face attachments
- **THEN** every drawn corner uses its original control point and the corresponding skin or rigid transform

#### Scenario: Local clip transition
- **WHEN** motion changes between compatible clips
- **THEN** the skeleton blends local channels before propagating transforms and chooses a short rotation arc

### Requirement: Native player evidence
The character option SHALL retain Demo3D input and gameplay, use local art and draw real animated geometry with its material textures.

#### Scenario: Native proof
- **WHEN** the bounded character proof runs on a supported macOS desktop
- **THEN** it checks the actual 1280 by 720 and 3840 by 2160 buffers, captures poses and verifies different pixels for different animation times at a fixed camera
- **AND** timing samples exclude captures and report present CPU time independently

#### Scenario: Default game
- **WHEN** the character option is absent
- **THEN** the existing courier and the original game path remain available without model files
