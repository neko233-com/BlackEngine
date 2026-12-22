## ADDED Requirements

### Requirement: Discover and preview local project edits

The headless editor SHALL advertise supported actions and SHALL preview a game or node edit using the same transformation as patch, without writing the document.

#### Scenario: Preview a node

- **WHEN** a caller previews a valid edit against the current scene revision and node ID
- **THEN** the response identifies the document, changed fields, current revision, predicted full-document revision and resulting node
- **AND** the document remains byte-for-byte unchanged

#### Scenario: Apply a preview

- **WHEN** a caller patches the same unchanged document with the same fields and revision
- **THEN** the resulting revision matches the preview and unrelated nodes remain intact

#### Scenario: Conflicting or invalid edit

- **WHEN** a supplied revision is stale, an option is ambiguous or the edit is invalid
- **THEN** the command fails without modifying project files

### Requirement: Locate scene nodes before editing

The editor SHALL support bounded read-only scene queries by case-insensitive literal substrings of a name or mesh. The result SHALL expose matching count, paging position, full document revision and stable numeric IDs in source order.

#### Scenario: Page through matches

- **WHEN** the caller asks for the next page using the same query and revision
- **THEN** each match occurs once in source order with id, name, mesh and parent
- **AND** nextOffset is null on the last page

#### Scenario: Reject invalid or stale requests

- **WHEN** a query is empty, a page is outside the allowed bounds, a node selector is mixed with a query or an expected revision is stale
- **THEN** the command reports an error without writing any project file
