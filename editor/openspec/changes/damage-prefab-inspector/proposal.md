## Why
A 2D author needs to choose the owning GameObject, assign the component script and map sprites to damage glyphs without changing runtime code for each edit.

## What Changes
Use the existing Scene atlas as a sprite source and the Project list as a script and prefab source. Provide a native Inspector for the damage component in opt-in demo2d gameplay projects. Keep opening a project passive.

## Impact
Editor only. Consumes damage-prefab-data, damage-text-runtime and damage-prefab-staging. This is not a general replacement for script reflection or arbitrary prefab graphs.
