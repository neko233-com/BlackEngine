## ADDED Requirements

### Requirement: Revision-bound inspection

The local editor SHALL compare the supplied document revision on game and scene reads before selecting a node, and refuse stale versions with exit code 3.

#### Scenario: A selected node was removed

- **WHEN** a caller supplies an obsolete revision and the previous ID
- **THEN** the read returns a revision conflict without returning data for the new scene

### Requirement: Apply local node edits as a single document change

The editor SHALL advertise and support an ordered scene edit array in preview and patch. It SHALL reject invalid or repeated IDs, fields, types, ranges and conflicting options without saving a partial result.

#### Scenario: Related nodes require simultaneous edits

- **WHEN** one batch changes the actor of a parent and its child to the same valid value
- **THEN** the editor validates the final hierarchy and returns an ordered list of local differences
- **AND** a patch against the same revision produces the full-document SHA-256 predicted by preview

#### Scenario: A candidate fails

- **WHEN** any operation fails or the scene changed since it was read
- **THEN** the editor preserves the existing file and returns a diagnostic without applying other operations

#### Scenario: No change is required

- **WHEN** the candidate bytes equal the original document
- **THEN** the response reports no changed fields and leaves the existing file untouched
