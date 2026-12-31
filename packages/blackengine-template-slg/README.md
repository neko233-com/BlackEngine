# BlackEngine-template-SLG

A pure Wang turn based grid strategy starter. `src/Strategy.wang` provides an 8×8 board, blocked terrain, unit movement range, attack range and damage, action limits, and control of a central objective. Callers advance movement and combat explicitly; unit state changes only through the command sequence.

```powershell
wang run src/main.wang
```

Gameplay API: `New()` creates a battle, `battle.Move()` moves a unit, `battle.Attack()` resolves an attack, `battle.EndTurn()` switches teams and scores the objective, and `Demo()` shows a unit clearing and capturing the objective. Replace coordinates, rosters, terrain, and scoring rules in `Strategy.wang`. This package provides the tactical rules core; a project can connect map presentation, campaign progress, unit resources, and input UI.

## Wang 1.0.11 headless qualification

Exact original dependency-free application entry and 5 original model tests: strict ownership 11 functions / 2 modules, zero diagnostics; Source VM, WBC and native each 5/5 on Mac ARM64 with official compiler (CWANG=0). Only checked import alias tokens in the existing entry/test changed; the model owner, assertions, fixtures and manifest entry are unchanged. Existing source entry actually printed:

`SLG template round=1 active_team=1 control=1:0 defender_hp=0`

Named installed application checkout smoke: actual free Linux x64 strict 11/2 and unchanged ordinary entry exact output, official two-row v3 lock e43e44a0 (shared source and clean generation). [Run 52879920112](https://github.com/neko233-com/BlackEngine/actions/runs/52879920112). Immutable source-only [release slg-template-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/slg-template-v0.1.0) freezes exact qualified branch source edd5de3e; no separate post-tag runtime repeat or library export API. This is a headless rules starter; no visual rendering, platform/device, production-scale simulation or gameplay quality claim.
