## ADDED Requirements

### Requirement: Local character inspection
The engine SHALL bound PMX/PMD inspection and use explicit local PNG inventory with unambiguous names. No imported label alone SHALL authorize filesystem reads.

#### Scenario: Valid sibling textures
- **WHEN** a selected model uses complete local PNGs under its textures directory
- **THEN** the inspector matches source slots and keeps the original model unchanged

#### Scenario: Numbered inventory takes priority
- **WHEN** one referenced numbered sibling exists and another required numbered sibling is missing
- **THEN** the host refuses the incomplete group even if the named directory has a file for the missing slot

#### Scenario: Malformed or incomplete replacement
- **WHEN** a texture is missing, linked, mismatched, oversized or escapes the approved root
- **THEN** the importer rejects the replacement before publishing any metadata

### Requirement: Independent preview budget
A selected high-density character SHALL be inspected with a bounded explicit texture and mesh budget which leaves unrelated runtime defaults unchanged.

#### Scenario: Large model
- **WHEN** a valid input is within the selected budget but exceeds ordinary scene limits
- **THEN** preview can proceed without claiming it fits the static scene budget

#### Scenario: Studio texture budget
- **WHEN** the caller opts into Studio image preparation
- **THEN** the host limits actual diffuse slots to 16, each PNG to 16 MiB and 4096 pixels per side, the complete input set to 32 MiB and decoding to 83,886,080 pixels
- **AND** ordinary skin preparation retains its 16,777,216 pixel budget

### Requirement: Independent model inspection and pose selection
The `be model check|proof|play` entry SHALL inspect an explicit model from a private snapshot, preserve source files and omit third-party assets from the distribution. An explicit bone motion SHALL take precedence over generated motion.

#### Scenario: No motion selected
- **WHEN** the caller omits `--motion`
- **THEN** Studio selects absolute-time idle for a recognized upright A pose, a simple turn for a usable unique head anchor or the bind pose otherwise
- **AND** the report identifies the selected mode without modifying bone bind transforms

#### Scenario: Explicit motion selected
- **WHEN** the caller supplies a VMD
- **THEN** Studio samples the bound clip without procedural overlays or reports a binding error
- **AND** an invalid clip cannot silently select a generated pose

### Requirement: Separate preparation from GPU evidence
The host SHALL distinguish CPU checks, offscreen GPU capture and interactive window playback.

#### Scenario: CPU check
- **WHEN** the caller requests `model check`
- **THEN** validate the model, images, pose and palette batches without creating a graphics context or saving an image

#### Scenario: Proof with textures
- **WHEN** the caller requests `model proof` for a valid textured model
- **THEN** read back the native 1920 × 1080 target and report whether a window was used
- **AND** compare RGB changes for texture sampling, pose and spatial filtering against the fixed-camera rest frame
