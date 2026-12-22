## ADDED Requirements

### Requirement: Structured file navigation
Adapters MUST return a separate executable and ordered argument vector for one supported project document with a positive one-based position. They MUST reject invalid manifests, unsafe paths, unrecognized executable names and project-contained tools.

#### Scenario: Two CLI conventions
- **WHEN** a valid project document name contains spaces and non-ASCII characters
- **THEN** the OpenIDEA adapter keeps it as one final argument following line and column switches
- **AND** the VS Code adapter returns one goto target with the position appended

#### Scenario: Untrusted project input
- **WHEN** an executable is under the project or a document traverses a parent directory
- **THEN** the plan fails with a diagnostic and no executable arguments

### Requirement: Offline tool integration
The packages MUST separate candidate discovery from launch, preserve Wang diagnostic position semantics, and keep optional tool configuration in memory.

#### Scenario: Compiler and language-server plans
- **WHEN** a trusted Wang executable or standalone wang-lsp binary is selected
- **THEN** the check plan uses a Wang source document and the stdio plan identifies the separate server
- **AND** neither launches a process nor writes project or user settings

#### Scenario: Diagnostic containing a supplementary character
- **WHEN** a diagnostic follows a Unicode scalar requiring a UTF-16 surrogate pair
- **THEN** VS Code navigation advances one additional code unit while preserving the reported line
