## Purpose
Allow a creator to edit and save project keyboard bindings in the native desktop editor, independently of gamepad or scene changes.

## ADDED Requirements

### Requirement: Keyboard authoring
Project Settings SHALL provide a bilingual Keyboard page for idle Demo2D and Demo3D gameplay projects, with virtualized search, one-shot key location, swap, unbind, multi-action selection, restore and reset.
#### Scenario: Find a binding
- **WHEN** the user locates a supported key in the focused settings window
- **THEN** reveal it even outside a previous search, without changing the binding unless a swap was explicitly armed
#### Scenario: Reserved reset
- **WHEN** R is pressed during location
- **THEN** do not assign or swap it; offer cancellation
#### Scenario: Template defaults
- **WHEN** there is no keyboard.settings.json
- **THEN** show 50 keys without creating a file: KeyA through KeyZ except KeyR, Digit0..9, Numpad0..9, ArrowLeft, ArrowRight, ArrowUp, ArrowDown and Space
- **AND** A/D/W/S and the respective arrows use 1/2/4/8, Q/E/Space use 16/32/64 only in 3D, 1/2/3 on either number row or numpad use 16/32/64 only in 2D, all others are unbound

### Requirement: Independent keyboard transactions
The editor SHALL save only explicit overrides to a regular project-root UTF-8 keyboard.settings.json of at most 4096 bytes with format be.keyboard/1, unique case-sensitive names and integer masks 0..127.
#### Scenario: Multi-action save
- **WHEN** two actions are selected and saved
- **THEN** store their combined mask for the next player build without changing gamepad, player, game or scene files or executing project code
#### Scenario: Unsafe or stale file
- **WHEN** settings are malformed, linked or changed externally
- **THEN** refuse to overwrite the file and allow explicit reload
#### Scenario: Draft protection
- **WHEN** a swap is pending on disk
- **THEN** one Undo restores both original bindings and Redo reapplies the swap; block closing or switching pages while unsaved and require confirmation before reloading
