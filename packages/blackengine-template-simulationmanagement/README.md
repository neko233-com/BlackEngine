# BlackEngine-template-SimulationManagement

A pure Wang simulation management gameplay core. `src/Settlement.wang` advances a day based on population, happiness, farm food, workshop goods, shop sales, construction spending, and upkeep. State changes only through explicit `AdvanceDay()`, `Build()`, and `AssignWorkers()` calls, making it a starting point for town, farm, factory, or shop management games.

```powershell
wang run src/main.wang
```

Gameplay API: `New()` creates a settlement, `state.Build(kind)` spends resources on a facility, `state.AssignWorkers()` checks population and facility capacity, `state.AdvanceDay()` settles one day, and `Demo()` runs a one week example. Rules use integer resources and an explicit day counter without wall clock or random input. This package provides the simulation core; projects can connect maps, building instances, quests, save data, and localized UI.

## Wang 1.0.11 headless qualification

Exact original dependency-free application entry and 6 original model tests: strict ownership 8 functions / 2 modules, zero diagnostics; Source VM, WBC and native each 6/6 on Mac ARM64 with official compiler (CWANG=0). Only checked import alias tokens in the existing entry/test changed; the model owner, assertions, fixtures and manifest entry are unchanged. Existing source entry actually printed:

`SimulationManagement day=7 population=8 money=-48 food=52 goods=0 happiness=77`

Named installed application checkout smoke is separate and pending. This is a headless rules starter; no visual rendering, platform/device, production-scale simulation or gameplay quality claim.
