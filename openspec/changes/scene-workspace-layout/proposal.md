## Why
Editor loses the split sizes on every restart. A large monitor and a laptop need different pixel sizes for the same workflow. The current splitter polls a later global cursor position and can accidentally commit interrupted changes.

## What Changes
Add local layout presets and three independent snapshots, scale against the original client dimensions, and make all three divider gestures reversible. This does not add arbitrary floating windows or store layout inside project assets.

## Impact
Editor, local preferences and native input tests. Project documents, player builds, game data and business commands are unaffected.
