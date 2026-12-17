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

### Requirement: Stable bindings for animated controls
A versioned canvas SHALL persist asset-local UIDs, allocate fresh identities for duplicates and preserve bindings across sibling edits and reloads.

#### Scenario: Reorder and reload an effect
- **WHEN** the author upgrades a positional document, adds a particle layer, moves it, saves and reloads the asset
- **THEN** the UID resolves to its new row and the parent still owns the same children
- **AND** deleting the selected element externally clears that selection on reload

#### Scenario: Scrub pooled particles
- **WHEN** the author visits ticks 0, 17 and 0 without editing the document
- **THEN** the decoded pool is reused and the original texture is restored
- **AND** the preview does not create a document edit

### Requirement: Frame-specific visual evidence
An isolated acceptance plan SHALL support stable layer references, absolute animation ticks and exact source texture RGB checks.

#### Scenario: Sample the launch control
- **WHEN** a plan selects a distant layer by UID and checks the launch control twice at tick 17 with a rewind in between
- **THEN** the report contains both sampled RGB values, coordinates and ticks
- **AND** the group verdict also checks the planned final texture digest

#### Scenario: Reject an invalid probe
- **WHEN** a planned point lies outside the texture or the color differs
- **THEN** the failed case identifies the instruction and reason
- **AND** an in-bounds mismatch preserves the measured color

### Requirement: Native text evidence
The Win32 host SHALL separate physical shortcut keys, committed text and composition updates. An isolated input run SHALL restrict native pointer and character messages to its own client and store evidence for every failed check.

#### Scenario: Replace text across a UTF-16 surrogate pair
- **WHEN** a user selects one supplementary character and starts a composition in the search field
- **THEN** the proposed replacement is visible while the filter uses the previous value
- **AND** committing the result creates one undo record

#### Scenario: Replay two independent clients
- **WHEN** each client has queued text or a pending surrogate pair
- **THEN** polling one client leaves the other client's messages intact
- **AND** losing focus clears uncommitted text

#### Scenario: Reject a case and finish the group
- **WHEN** a native input case fails an assertion or its screenshots disagree with the reviewed digest
- **THEN** the PM group fails with evidence for that case and still evaluates the other cases
- **AND** no desktop input, clipboard or user project code is used

#### Scenario: Review a native group offline
- **WHEN** a native input group produces its PM verdict
- **THEN** a script-free HTML index lists cases in manifest order with links to verified replays and their last captured frames
- **AND** the overview separates the group verdict from overall readiness, shows stale snapshots, distinguishes failed checks from frame mismatches and omits images for runner errors
- **AND** the CLI and JSON records remain data-only

### Requirement: Transactional workspace gestures
The native Studio client SHALL use the same relative splitter behavior in the editor and admin layouts, preserving their independent size preferences. Native replay SHALL only invoke approved in-memory controls.

#### Scenario: Drag across several steps
- **WHEN** the pointer presses a splitter away from the exact panel edge and moves across the window
- **THEN** the panel follows the difference from the grab point, with bounds applied independently per axis
- **AND** an Escape, focus loss or viewport resize restores the starting preference without switching templates

#### Scenario: Review a captured drag
- **WHEN** a replay captures the window during a gesture
- **THEN** the image, hit rectangles, semantic target and client-pixel path are available offline
- **AND** a mismatched target, missing native delivery or altered destination fails verification
