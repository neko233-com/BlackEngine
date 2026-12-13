## ADDED Requirements

### Requirement: Typed damage component data
The editor SHALL accept only the blackengine.damage-prefab/1 schema, in unescaped ASCII JSON of at most 4000 bytes, containing one format, nonnegative int32 node, safe script identifier, boolean enabled, ten integer digits in 0..255, six uppercase hexadecimal color characters, duration of 1..180 ticks and size of 1..24.

#### Scenario: Invalid field
- **WHEN** a field is missing, duplicated, unknown, malformed or out of range
- **THEN** an invalid document cannot save and an invalid edit does not change history

#### Scenario: Script name is not a path
- **WHEN** a script name fails `[A-Za-z][A-Za-z0-9_]{0,47}` or matches CON, PRN, AUX, NUL, COM1–9, LPT1–9, main, gameplay or damage_binding regardless of case
- **THEN** refuse the binding without importing or executing any script

#### Scenario: Undo after a save
- **WHEN** the author changes a digit, saves, undoes and redoes it
- **THEN** the previous digit is dirty and the saved digit is clean

### Requirement: Conditional prefab replacement
An explicit save SHALL replace only the existing assets/damage.prefab in the project bound to assets/main.scene, under a destination lock with a checked snapshot, without running project code.

#### Scenario: External edits and links
- **WHEN** the file has changed, disappeared, become linked, exceeded its byte limit or cannot be read
- **THEN** refuse to overwrite or create anything at the destination and retain the local draft

#### Scenario: Competing editors
- **WHEN** two editors save different drafts from the same base
- **THEN** the first save succeeds and the second retains its unsaved changes without overwriting the first
