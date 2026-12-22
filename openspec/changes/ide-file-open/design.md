## Context

The CLI already validates physical paths and obtains structured argument vectors from its Wang adapters. Reuse these boundaries.

## Goals / Non-Goals

Allow one explicit launch without writing user settings. Keep preview independent of installed window systems. An accepted process start cannot establish that the editor placed the cursor.

## Decisions

- An exact leading `open` grants permission for this invocation only. No project file may set it.
- Check the source document against the report's byte offset and scalar column. Reuse the adapters for UTF-16 and original scalar columns.
- Use the selected installed tool's directory for process startup. Pass one list element per argument. Refuse project-contained executables, linked components and arbitrary script files.
- Keep the temporary recorder outside the project and the shipping dependency graph.

## Risks / Trade-offs

The caller must trust the selected installation. A matching binary name does not establish publisher identity. Position validation cannot detect edits that leave the relevant location unchanged.
