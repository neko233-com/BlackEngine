## ADDED Requirements

### Requirement: Explicit IDE dispatch
The CLI MUST start only the caller-selected, validated tool on an explicit `ide open` command. The default navigation and task commands MUST remain read-only.

#### Scenario: Launch with a non-ASCII project file
- **WHEN** the user requests open for a document containing spaces and non-ASCII text
- **THEN** the trusted host passes the adapter's ordered arguments directly to the selected tool
- **AND** a preview of the same request does not launch the tool

#### Scenario: Reject an unsafe selection
- **WHEN** a document, report or tool is linked, or the tool is project-local or an arbitrary script
- **THEN** the host rejects the launch before starting the tool

### Requirement: Wang error navigation
The CLI MUST accept a project-relative Wang diagnostic report and a one-based optional row. It MUST bind the position to the explicitly named source file.

#### Scenario: Diagnostic following an emoji
- **WHEN** the source and report agree on the byte offset, line and scalar column
- **THEN** VS Code receives the corresponding UTF-16 column and OpenIDEA receives the original scalar column

#### Scenario: Report references another document
- **WHEN** a diagnostic references another file or an inconsistent position
- **THEN** the command fails with no launch
