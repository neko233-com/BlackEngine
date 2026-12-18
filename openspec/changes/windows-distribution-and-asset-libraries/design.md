## Decisions
- Windows tools share one file selection. Validate plans separately from release. Keep project data outside the distribution.
- Read a small directory in a Wang package, then only the requested catalog. Verify SHA-256, deduplicate content, publish the group index last. Resolve stable names in a Wang client. No package code execution during asset operations.
- Keep UI presets and shader code optional. Attribute Windows GPU readback separately from pure math tests.

## Ownership
Windows scripts and release tests, UI package and examples, shader package and GPU tests are distinct. Integration owns the CLI, asset catalogs and library, and interface lock.

## Risks
Generated installer behavior requires a separate authorized installation test. Index changes cannot overwrite user material. Imported assets remain project data and need explicit game bindings.
