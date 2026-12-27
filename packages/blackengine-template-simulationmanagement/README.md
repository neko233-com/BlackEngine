# BlackEngine-template-SimulationManagement

A pure Wang simulation management gameplay core. `src/Settlement.wang` advances a day based on population, happiness, farm food, workshop goods, shop sales, construction spending, and upkeep. State changes only through explicit `AdvanceDay()`, `Build()`, and `AssignWorkers()` calls, making it a starting point for town, farm, factory, or shop management games.

```powershell
wang run src/main.wang
```

Gameplay API: `New()` creates a settlement, `state.Build(kind)` spends resources on a facility, `state.AssignWorkers()` checks population and facility capacity, `state.AdvanceDay()` settles one day, and `Demo()` runs a one week example. Rules use integer resources and an explicit day counter without wall clock or random input. This package provides the simulation core; projects can connect maps, building instances, quests, save data, and localized UI.
