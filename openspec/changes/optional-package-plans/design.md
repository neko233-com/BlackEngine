## Design

The Wang catalog records aliases, scopes, paths and verified Git pins. Resolve shared packages once, refuse conflicting versions and plugin aliases, and validate the manifest and lock before describing a change. Keep dependency suggestions as data. Only a caller's separate opt-in may modify its project. Declare engine-tree dependencies explicitly because they can reference files outside an independent package directory.

## Verification

Compare a temporary manifest and lock to the exact local plan and use a tiny real project to exercise representative aliases. Record VM, native, ownership and package-graph evidence independently. No network resolution.
