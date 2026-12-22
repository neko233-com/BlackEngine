## Context

A trusted host reads the current project marker and validates ordinary source files and tool locations. Wang package APIs prepare argument lists with a separate executable. Only discovery accesses the filesystem. Candidate locations come from the trusted host.

## Goals / Non-Goals

Check native path syntax for both platform families, constrain files to ScriptIde roots, keep both navigation contracts independent, and expose tools without modifying workspace settings. Do not implement an IDE binary, a VSIX, an OpenIDEA Wasm component or an LSP server.

## Decisions

- Require BlackEngine project format 1 with a source entry or gameplay module. Project data cannot select the executable.
- Absolute paths and one-based line/column numbers travel as data. Select OpenIDEA's explicit position switches to avoid suffix ambiguity and VS Code's goto form.
- Keep compiler scalar columns and VS Code UTF-16 columns distinct. Check the declared source line before mapping a diagnostic.
- Retain explicit Wang binary and stdio LSP arguments, never an executable string with embedded options.

## Risks / Trade-offs

Filesystem races, trusted installation policy and path aliases require verification by the launching host. A plan or an existing file cannot certify a working install or installed extension. Tests use no graphical process.
