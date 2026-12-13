## ADDED Requirements

### Requirement: Explicit particle authoring
GPU gameplay projects SHALL offer a searchable bilingual Tools entry with editable particle parameters and a Canvas checkbox. Opening it MUST NOT run code, build a game, or write a file.

#### Scenario: First configuration
- **WHEN** a user opens the tool on a GPU gameplay project with no particle file
- **THEN** show editable defaults, allow undo and redo, and create assets/particles.json only on explicit save

#### Scenario: Invalid data
- **WHEN** the file is invalid, oversized, unsafe or ambiguous, or the user enters a value outside the contract
- **THEN** reject the operation, display an explanation and leave disk contents intact

### Requirement: Guarded persistence
The Inspector SHALL lock and recheck the original file revision before an atomic save and preserve drafts on conflicts.

#### Scenario: Another writer
- **WHEN** the file changes, disappears or appears while a draft is open
- **THEN** refuse a stale save, preserve the draft and offer explicit reload with discard confirmation

#### Scenario: Recover an edit
- **WHEN** the user cancels field input, undoes a change or redoes one
- **THEN** only the panel draft changes, not the scene or player settings
