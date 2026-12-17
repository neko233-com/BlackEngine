## Why
Expose the existing Spine runtime to standalone games without copying the engine, importing sibling source files or registering a builtin.
## What Changes
- A standalone game SHALL be able to import the engine Spine 4.3 subset via a Wang path package without depending on the engine application.
## Capabilities
### New Capabilities
- `expose-spine-package`: Expose the existing Spine runtime to standalone games without copying the engine, importing sibling source files or registering a builtin.
## Impact
Only packages/spine43, tests and relationship documentation. Independent consumers maintain their own assets and build gates. Do not fabricate remote links, submodule revisions or platform claims.
