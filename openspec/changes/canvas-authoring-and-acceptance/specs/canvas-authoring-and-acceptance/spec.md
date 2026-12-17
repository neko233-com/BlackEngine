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
