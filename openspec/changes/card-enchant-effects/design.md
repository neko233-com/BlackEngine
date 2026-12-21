## Context

A card is drawn in screen pixels using a centre, full width and height, and clockwise tangent tilt. The host owns a single live OpenGL context and calls the overlay after a completed card batch.

## Goals / Non-Goals

Keep motion attached to cards and derived from supplied milliseconds. Preserve card legibility, the GUI context and simulation state. No GPU assets on disk or generated code.

## Decisions

Create a smooth procedural glow atlas and a reusable vertex stream in New. Evaluate closed-form particle trajectories, colour and size curves at the supplied time. Rotate local coordinates with the same transform as the card. Use per-vertex colour bytes and save and restore GL attributes around the additive pass. Release all owned storage and the texture before closing the window.

The subject pass takes measured pixel landmarks from the original art sheets. Dawn tiles are cropped at column × 512 + 1 and row × 768 + 5 with extent 510 × 760. Dusk uses column × 529 + 5 and row × 743 + 1 with extent 519 × 740. The eight effects share the card transform and keep the painted artwork still. Asset changes require reviewing both landmark coordinates and independent image tests.

## Risks / Trade-offs

Requires compatibility OpenGL on supported desktop hosts. GPU readback evidence belongs to the host where the probe ran. Timings are visual only.
