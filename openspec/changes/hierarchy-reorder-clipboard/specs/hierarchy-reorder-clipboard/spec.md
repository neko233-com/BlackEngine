## ADDED Requirements

### Requirement: Sibling order
Authors SHALL be able to reposition selected rows in a stopped Scene with pointer drag or keyboard without changing stable IDs or mesh properties.

#### Scenario: Multi-row move
- **WHEN** the author drags selected siblings to a valid insertion line
- **THEN** the selected nodes move as one ordered block, preserve active selection and produce one undo step
- **AND** cancellation, invalid drops and unchanged order leave the document untouched

#### Scenario: Keyboard nudge
- **WHEN** Ctrl+Up or Ctrl+Down is pressed with normal unfiltered Hierarchy focus
- **THEN** each selected run moves at most one available sibling without wrapping

#### Scenario: First and last sibling
- **WHEN** an author chooses the first or last sibling command
- **THEN** the selection moves as a stable block to the chosen end of the root list

### Requirement: Scene-local copy
An object copy MUST capture selected source records at copy time, independent of later changes, without using system text as scene data.

#### Scenario: Paste
- **WHEN** the author pastes a valid snapshot after editing or deleting the source
- **THEN** new IDs are selected in source order and one undo restores the previous scene and selection
- **AND** invalid or oversized changes do not partially edit the document
- **AND** only an explicit save writes the new order and objects to the project

#### Scenario: Deferred cut
- **WHEN** Ctrl+X marks a selection and the author pastes after a different target
- **THEN** move the marked rows once without allocating IDs or deleting them at cut time
- **AND** Escape, an intervening document edit or replacing the clipboard cancels the pending move
- **AND** Undo restores the exact prior sibling order and paste-target selection
