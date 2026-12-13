## Context
The runtime configures decimal digits by 32-pixel sprite indices, not by asset paths supplied by the prefab. No project code is evaluated while opening or editing a prefab.

## Goals / Non-Goals
Preserve the original byte digest for conflict checks and use compact deterministic JSON for comparing edits. Do not mutate the scene, script or atlas, create missing prefabs or discover types by executing code.

## Decisions
Reuse the bounded source tokenizer. Reject escaped keys, invalid numbers, unknown fields, duplicate fields, unsafe script identifiers and malformed digit tables. Keep the last 48 edits and their starting point. Read the UTF-8 manifest from a bounded, single-link snapshot under the document root instead of assuming the process-wide file-system root is still the same. Verify the scene through the shared scene-path resolver. Replace only an existing regular file under the destination mutex. Compare exact bytes again immediately before replacement, and verify the result. Node existence and script selection belong to the UI and build pipeline.

## Risks / Trade-offs
The named mutex serializes cooperating editor instances, not arbitrary writers. Byte-level changes outside the editor require reloading. This document is specific to the opt-in component contract, not a general-purpose prefab importer.
