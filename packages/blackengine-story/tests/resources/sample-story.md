# Gate Guard

- storyId: gate_guard
- title: Gate Guard

---

## Halt `greet`

- nextId: ask

**Guard**

Halt. State your business.

### 命令

- sfx: assetId=sfx_halt, volume=0.9

## Ask `ask`

**Guard**

Will you show your pass?

### 选项

- Show pass -> pass | hasItem:pass | r_show_pass
- Refuse -> refuse

### 命令

- bgm: trackId=bgm_tense

## Pass `pass`

- nextId:

**Guard**

Go ahead.

## Refuse `refuse`

- nextId:
- nextStoryId: gate_guard_fail

**Guard**

Then leave.
