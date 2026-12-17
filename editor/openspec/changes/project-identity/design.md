## Context

Player metadata determines both installation and hot-update identity. Incomplete older projects must still be editable.

## Decisions

Inspect the bounded player.settings.json snapshot, not a manifest-supplied path. Validate the four fields against the engine contract. Never create a writable document for this file. Expose the current values in Game, the Project pane and --inspect player. Recheck before native gameplay launch. No command executes on open.

## Risks / Trade-offs

Concurrent changes to different documents cannot share a revision; the trusted engine must still revalidate at build time. Unknown schemas, linked files or malformed content report unavailable identity rather than fallback IDs.
