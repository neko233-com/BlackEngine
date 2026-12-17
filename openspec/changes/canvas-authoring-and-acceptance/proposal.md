## Why

A designer needs to edit a world panel, see its effect in the same session and give reviewers reproducible visual evidence. Particle effects must follow the same hierarchy as controls.

## What Changes

- Add a visual editor for existing canvas assets, a bounded history and conflict-aware reload.
- Integrate pooled particles into the ordered software canvas stream.
- Connect isolated input replay and image evidence to PM acceptance groups. Exercise the native Windows player separately.

## Impact

The engine, editor and PM retain separate entry points. The canvas file format stays at BECANVAS1. Existing GPU renderers do not inherit software batch performance claims.
