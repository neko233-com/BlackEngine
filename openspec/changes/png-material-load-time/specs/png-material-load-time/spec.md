## ADDED Requirements

### Requirement: Byte-exact material texture loading
The material PNG load path SHALL preserve the ordered RGBA output and reject invalid inputs under the existing resource limits.

#### Scenario: Overlapping repetition
- **WHEN** an accepted compressed stream refers to a short repeated pattern crossing a vector boundary
- **THEN** every produced byte matches the sequential reconstruction, including the last partial packet

#### Scenario: Invalid stream
- **WHEN** a match exceeds the declared output, refers outside its history, or the file checksum is invalid
- **THEN** decoding fails without returning partial pixels

#### Scenario: Evaluating performance
- **WHEN** a first-load optimization is considered for the shared path
- **THEN** a bounded native comparison reports the relevant stage timing and verifies output equivalence before adoption
