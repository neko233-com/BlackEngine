## Context

The portrait material is shared by different views. The original illustration uses 625 source units per side. The close-up supplies a separate elapsed time and a pointer look offset.

## Goals / Non-Goals

Draw independent procedural layers over the existing EMBER illustration. Restrict the new work to the large portrait. Preserve hand hit areas, card numbers, animated thumbnails, summoned units and other cards.

## Decisions

- Use bounded Hermite segments in seconds for the foreground leaf. Sample the same scalar functions in the headless test and the Wang uniform setup.
- Use the existing six-second visual clock and shared full-card path. Construct leaf lobes, veins, eyelids, pupils and whiskers in local coordinates. Let the far leaf move behind an ear matte while the front leaf overlaps the outer whiskers.
- Compare a single inspection with its layer-free control at matching times. Check reference patches, loop closure and return to the table. Reuse the verified GUI dependency.

## Risks / Trade-offs

The ear matte is specific to this illustration. Keep pupil displacement small and use a fixed highlight so the face remains legible at HD. The HD comparison establishes the rendered effect only on the tested driver.
