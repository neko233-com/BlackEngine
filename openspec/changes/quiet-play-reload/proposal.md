## Why
The installed Editor and running process can differ. Users expect Play to pick up saved gameplay and asset changes without permanent Live indicators.

## What Changes
Start a watched solo GPU session after project trust, retaining docking and transport. Guard MSI replacement and verify the running binary.

## Capabilities
### New Capabilities
- `quiet-play-reload`: The installed Editor and running process can differ. Users expect Play to pick up saved gameplay and asset changes without permanent Live indicators.

## Impact
Use engine -EditorPlay -WatchCode on the existing job. Trust is scoped to the opened project in memory, not the MSI, and is not inferred from project files. Only accept a complete PID record, verified against a live job member and player image. F6 and distribution builds stay isolated. Direct installs fail closed when the editor is running; authorized updates use guarded system close.
