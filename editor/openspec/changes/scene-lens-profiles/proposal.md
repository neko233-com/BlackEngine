## Why
The former height-only Scene lens produces pronounced wide-angle stretching as the viewport gets wider. Artists also need to inspect silhouettes without grid lines or slot labels.

## What Changes
- Use an aspect-aware natural lens by default in perspective, with telephoto and classic alternatives.
- Add independent grid and slot label visibility settings for the Scene.
- Cover projection, switching, native WGL readback and picking without touching Game or player assets.

## Impact
Editor-only navigation and drawing state. No serialization change.
