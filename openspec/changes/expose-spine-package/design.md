## Context
Expose the existing Spine runtime to standalone games without copying the engine, importing sibling source files or registering a builtin.
## Goals / Non-Goals
Only packages/spine43, tests and relationship documentation. Independent consumers maintain their own assets and build gates. Do not fabricate remote links, submodule revisions or platform claims.
## Decisions
Use trusted native tooling and Wang source. No implicit network, publishing, or project code execution via assets. Stable IDs for changes; integration evidence kept under build/.
## Risks / Trade-offs
Validate only on available hardware. Third-party format subsets are not official SDKs. No commits or remote publication.
