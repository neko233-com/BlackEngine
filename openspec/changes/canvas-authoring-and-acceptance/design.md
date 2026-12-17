## Context

Human editors and agents need the same hit geometry and durable evidence after frequent changes. A task can change while a test is running.

## Decisions

- Rebuild child links on invalidation and traverse in stable depth-first order. Only merge adjacent draws that share the atlas and blend state. Keep pooled records valid until the next batch begins.
- Place effects in their parent's pixel coordinate space. Keep the particle pool caller-owned and independent of pointer routing. Refresh once on expiry.
- Use isolated text drafts with a saved baseline. Poll inactive drafts for verified external revisions. Never apply an automatic reload during edits or capture.
- Run allowlisted gestures against temporary canvas copies with the editor's recording backend. Keep structured state, full-resolution images, hit rectangles and a PM verdict for each group. Require a specific build version and both plan and board digests. A separate Windows probe targets only its own hidden client.

- Split geometry preparation from painting. Keep a private hardware context per opted-in designer, restore the calling context and defer readback until an image consumer requests the result. The GPU renders the asset texture. The isolated host still records window chrome and text.
- Keep file rows as positional IDs in BECANVAS1. Move siblings by permuting the affected subtree and updating internal parent references in one transaction. Warn before the first move. Offer an explicit upgrade to BECANVAS2. Append a UID to each row and persist an allocation watermark. Keep parent links positional. On reload resolve external bindings by asset and UID and clear a deleted selection. After the first successful V2 save discard V1 undo entries.
- Allocate particle slots at decode time. Sample staggered trajectories from an absolute integer tick, with a cap of 1024 particles in 32 emitters per asset. Reuse the decoded asset while scrubbing. Freeze automatic advancement during editing gestures.
- Sample the unmasked RGB texture at local coordinates. Record the measured value, point and tick for each valid probe. Reject an out-of-range point even if the requested color is black. The final frame hash remains a separate acceptance condition.
- Capture PM interaction failures as data. Validate the topmost hit before dispatching and refuse unrelated confirmation prompts. A failed assertion preserves its measured value and a full frame.

## Risks and limits

A texture hash does not cover the desktop compositor. Changes to the system font can affect the diagnostic PNG. Hardware rendering, desktop editing and interactive game code reload require separate checks. Controls removed from a positional file may shift later external IDs.

## Native input and project search

Keep composition outside the committed value until a result arrives. UTF-16 surrogate state belongs to one HWND and is reset on blur. Restrict the message pump to the owned window and thread messages. Use the same key, text and pointer dispatch functions in the native Studio replay. Feed synthetic preedit and result clauses at the post-IMM boundary to avoid depending on the machine's selected language. Never request desktop focus in this run. A real input method can send synchronous messages outside the queue, which still needs live validation.

The Project dock shares scalar positions and edit history. It keeps its own measurement cache and capture lifetime. Search changes update the metadata filter. Changes to the selection alone only affect the text presentation.

Bind reports to the exact input plan bytes. Recompute assertion values from the trace and frame digests from disk before trusting archived evidence. Use per-case sessions under a common reviewed PM version and keep full digests alongside the compact frame reference. Studio, the project editor host and the game player have distinct validation boundaries.
