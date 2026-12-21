# wang-fsm

English | [简体中文](README-CN.md)

Deterministic finite state machine for Wang: explicit states, guarded transitions, priorities, wildcard state/event matching and an audit log. Pure Wang, no dependencies.

## Features
- `New`, `AddState(name, onEnter, onExit)`, `AddTransition(from, event, to, guard, action, priority)`
- `SetGuard(name, bool)`, `Start(state)`, `Send(event)`, `CanSend(event)`, `AvailableEvents(events)`, `LogText()`
- Guards: `""` always passes, otherwise guard value must be `true`/`1`
- Priority: exact state > wildcard state; exact event > wildcard event; then higher priority; ties keep declaration order
- Log records `exit:<state>`, `action:<name>`, `enter:<state>` in deterministic order; `Start` clears the log and fires `OnEnter`

## Test
```bash
wang test tests/Fsm.test.wang
wang test --native tests/Fsm.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang
```

## Resources
- `src/resources/manifest.json`, `src/resources/default-fsm.json`; `src/Resources.wang`: `ManifestJson`, `ValidateManifest`, `ValidateDefaults`
- Test fixture lives separately in `tests/resources/sample-fsm.json`.
