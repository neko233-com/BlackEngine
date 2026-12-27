# BlackEngine-template-SLG

A pure Wang turn based grid strategy starter. `src/Strategy.wang` provides an 8×8 board, blocked terrain, unit movement range, attack range and damage, action limits, and control of a central objective. Callers advance movement and combat explicitly; unit state changes only through the command sequence.

```powershell
wang run src/main.wang
```

Gameplay API: `New()` creates a battle, `battle.Move()` moves a unit, `battle.Attack()` resolves an attack, `battle.EndTurn()` switches teams and scores the objective, and `Demo()` shows a unit clearing and capturing the objective. Replace coordinates, rosters, terrain, and scoring rules in `Strategy.wang`. This package provides the tactical rules core; a project can connect map presentation, campaign progress, unit resources, and input UI.
