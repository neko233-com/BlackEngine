## Context

The existing command opens a validated project, sets its sandbox and uses a single source revision. A batch operates only on that scene. The CLI treats the array as data.

## Decisions

- `Source.wang` uses its own token offsets and original source slices. The scene is indexed once for editing. Validate the final hierarchy, including matching parent and child actors, together.
- `AgentEdit.wang` accepts 1–64 unique exact integer IDs, with up to six editable fields per node and a 16,384-character envelope. Decode string values with bounded Unicode handling. Preserve large IDs and numeric tokens without conversion to floating point.
- `Project.wang` shares the existing preview validation, save lock, baseline comparison and atomic replacement. It rejects mixed single and multiple selectors, skips a no-op write and reads no files from an edit payload.
- `AgentSceneBatch.test.wang` checks the contract. `SceneBatch.test.wang` checks source preservation. `source_project.ps1` exercises the process boundary. The initial macOS evidence is limited to an isolated local project and a prebuilt editor.

## Risks

Command-line length limits vary. Use smaller requests within the host limit. A stale revision requires a fresh read and deliberate reapplication. There is no claim of atomicity across documents or protection from a writer that ignores the file lock.
