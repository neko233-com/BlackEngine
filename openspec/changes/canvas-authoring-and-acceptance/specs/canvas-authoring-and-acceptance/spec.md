## ADDED Requirements

### Requirement: Ordered UI effects
Canvas effects SHALL share the painter order and ancestor masks of controls and SHALL ignore pointer events.

#### Scenario: Transparent particles behind a button
- **WHEN** two compatible effects overlap a later button
- **THEN** the button remains visible and clickable
- **AND** moving the parent changes its entire subtree order without changing node IDs

#### Scenario: A blend boundary disappears
- **WHEN** the last additive particle expires between two compatible controls
- **THEN** the surface refreshes without the particle and the remaining adjacent controls merge
- **AND** subsequent static draws reuse the refreshed texture

### Requirement: Editable world UI
The editor SHALL hold a bounded, reversible draft for an existing canvas and SHALL preserve the original bytes of untouched fields.

#### Scenario: Drag interruption
- **WHEN** capture or foreground focus is lost during a resize
- **THEN** the draft and undo count remain unchanged

#### Scenario: A second writer publishes
- **WHEN** a new version arrives while the designer has local changes
- **THEN** the existing draft remains available and a stale save fails
- **AND** an idle clean session reloads a verified revision without restarting

### Requirement: Reviewable automation
The acceptance runner SHALL bind results to the selected tasks, input version, board revision and plan revision.

#### Scenario: Visual evidence
- **WHEN** a planned group clicks a control, enters text and verifies the result
- **THEN** the recording backend saves the full frame, hit regions and measured state for each case
- **AND** missing evidence, a mismatched frame or a stale revision prevents approval

#### Scenario: Isolated native input
- **WHEN** the hidden Windows Demo2D verifier receives a valid client gesture
- **THEN** the player reports consumed state and frame pixels
- **AND** it rejects invalid coordinates and out-of-sequence pointer transitions

### Requirement: Hardware canvas evidence
A requested hardware canvas SHALL issue one draw per contiguous blend and atlas run, restore the caller's graphics context and report device failures explicitly.

#### Scenario: Ordered mixed UI on hardware
- **WHEN** the verifier submits buttons, glyphs and overlapping alpha and additive particles, moves the particles and then expires them
- **THEN** the three frames report three, three and one hardware draws respectively
- **AND** each readback matches the reference RGB buffer at every pixel

#### Scenario: An unsuccessful submission
- **WHEN** geometry exceeds capacity or the glyph reference is invalid
- **THEN** the stale frame cannot be read as a new result
- **AND** a valid subsequent clear and draw can succeed on the same device

#### Scenario: Editing on the same device
- **WHEN** the designer switches to hardware and edits or reloads a canvas of unchanged dimensions
- **THEN** subsequent draws reuse one device until the size or backend changes or the session ends
- **AND** a failed hardware request displays a diagnostic without silently painting a software frame

### Requirement: Reversible sibling ordering
The designer SHALL restrict reordering to siblings, retain all descendants and rewrite positional parent references in one undoable transaction.

#### Scenario: Drop after a branch
- **WHEN** an author confirms the first valid reorder and drops a control after a sibling with children
- **THEN** each branch retains its children and a single undo restores the original bytes and selection
- **AND** interrupted gestures and rejected destinations do not consume undo history

#### Scenario: An invalid planned interaction
- **WHEN** a case points outside the authoring board, enters text without a focused field or asserts an incorrect sibling index
- **THEN** the case fails with a step number, reason and visual evidence
- **AND** other cases in the same group can still run
