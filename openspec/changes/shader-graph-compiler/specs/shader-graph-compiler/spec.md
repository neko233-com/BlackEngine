## ADDED Requirements

### Requirement: Validate an authored node graph atomically

Compilation SHALL accept only a bounded `be.shadergraph/1` document with unique keys, unique node ids, exact kind fields and references that form one acyclic graph with a single Output.

#### Scenario: Duplicate key or cycle

- **WHEN** a graph repeats a property name or wires a dependency loop
- **THEN** compilation fails with an error, no hash is published as valid and target emission returns no source

#### Scenario: Dead nodes or declaration order

- **WHEN** unreachable nodes are present or reachable nodes are declared in another order
- **THEN** the graph hash and emitted source are unchanged because only reachable nodes in deterministic topological order are included

### Requirement: Emit backend-specific fragment source

Each supported target SHALL generate a self-contained fragment shader with the documented input and binding contract.

#### Scenario: WGSL, GLSL 1.20 and MSL targets

- **WHEN** a valid graph is emitted for `wgsl`, `glsl` or `msl`
- **THEN** the Code result has a stable target-specific hash and source containing the target entry point, inputs and resource bindings

#### Scenario: Unsupported target

- **WHEN** a caller requests HLSL or an unknown target
- **THEN** emission fails with `expected target wgsl, glsl or msl` and no source

### Requirement: Preserve the active graph on rejected edits

Numeric edits SHALL validate a candidate graph before returning replacement text.

#### Scenario: An edit creates a cycle or bad reference

- **WHEN** a caller edits a reference into a cycle or out of range
- **THEN** the returned Revision keeps the original text and reports the validation error
