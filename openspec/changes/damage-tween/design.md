## Context
Damage numbers have a single simulation lifetime. HUD and world share a bounded sprite batch.
## Goals / Non-Goals
Use the same pure Wang sampler in new projects and the trusted Inspector. No general timeline editor or runtime script evaluation in the Inspector.
## Decisions
Optional pair: tween (rise, punch, arc, bounce, wave, shake, burst in index order) and power (25..200 integer percent). New projects use punch 100. Require a script line // BlackEngine:damage-tween/1 and adjacent damage_motion.wang for this interface. No migration by opening a project. Sample normalized age per digit with a stable side, output x/y in em relative to 0.75 em centers, scale and opacity. Stage the settings in configure(pool, kind, power). Reuse poses instead of allocating general tween objects in the emission loop.
## Risks / Trade-offs
Custom scripts can differ from the reference sampler. Legacy assets require explicit migration. Preserve full-number drawing and existing lifetime.
