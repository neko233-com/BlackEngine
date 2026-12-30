# BlackEngine CaptureTap

Independent package candidate for the sole existing CaptureTap source. It uses the exact stable RenderGraph package `rendergraph-v0.1.0` (`bbf0a044d79efae27a9ee8a3a1170c95be8c83d3`), named dependency `Graph`. The authored exact v3 lock must be verified against Wang 1.0.11's real resolver before any stable source tag. No copied Graph implementation or alternate old API. Requires Wang1.0.11 and BlackEngine>=0.5.0; actual earlier original pure descriptor tests were qualified on BlackEngine0.5.0 scope, not future engine versions.

See [exact contract and prior source witness](docs/RenderCaptureTap.md). Game-owned named RenderGraph resources, capture side-effect pass, bounded staging descriptor/fence/lease/cadence only. Actual backend-owned GPU texture lifetime and async staging/fence/provider are separate; no OS desktop, screenshot, microphone, recording codec or external broadcast. Do not release or repin consumers until exact package-local and external all-Git installed graph checks pass.

## Development 0.2.0: read-only live lease authority

`Session.ValidateLease(frame)` checks exactly the current private leased row (owner, session/source generation, feed, slot/ticket, sequence/time/extent and exact positive completed fence). Repeat validation does not consume, change counters or authorize physical GPU pixels; `Release` delegates this same check. An application adapter serializes validation→detached copy→commit/release with the actual owning provider. Do not treat a constructible Frame receipt or matching scalars alone as proof of a live lease. Wrong owner/session/source generation/fence, reserved, released, stale and closed refuse. Immutable 0.1.0 source tag retained; this development 0.2.0 source requires exact affected three-mode package and external installed qualification before stable tag.

## Development 0.2.1: exact shared clock authority

`Session.MatchesClock(sessionGeneration,epochUs)` verifies the owner-local private StartUs and generation while recording/draining. A rational cadence interval alone does not prove the exact epoch; an adapter must verify both capture and recorder private clocks before one explicit rebase and copy. Wrong epoch even by 1µs, wrong session generation and closed state refuse without mutation. Prior 0.2.0 live lease scope already independently passed exact affected package/external 1/1 each Source/WBC/native on Linux stock0; immutable tag remains, no source rewrite. New clock scope pending exact affected qualification and external installed tag consumer.
