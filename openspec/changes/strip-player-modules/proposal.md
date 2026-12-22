## Why

Projects need a reproducible way to omit optional modules and to check proposed updates against what a player actually contains.

## What Changes

- Define four module reachability levels, explicit preservation, platform filters and exclusion conflicts.
- Generate the compiler input from the approved set. Verify the resulting WANGWBC1 archive and package report.
- Record a per-build module manifest and reject incompatible update candidates during preflight.

## Impact

This is a build and compatibility gate. It grants no permission to execute or distribute code.
