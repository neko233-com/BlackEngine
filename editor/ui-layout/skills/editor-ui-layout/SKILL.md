---
name: blackengine-editor-ui-layout
description: Use the pure BlackEngine editor grid geometry and DrawList card paint/hit packet; not a visible host or text renderer.
---

Use `GridPaint.CreateCards`, fit the returned `GridLayout.Cards` with `FitColumns`/`FitSpans`, then `GridPaint.BuildCards` using bounded geometry, IDs, RGB/opacity and command/hit budgets. Inspect `Ok` before consuming `Data` or `TopHit`; preserve accepted frames on failure. Access model rectangles through `CardAt`, and do not rebind the model's observation alias as a replacement for real storage. Maintain exact tagged `Paint` source package and no raw/native window authority. See README for exact commands and separate VM/WBC/native scope.
