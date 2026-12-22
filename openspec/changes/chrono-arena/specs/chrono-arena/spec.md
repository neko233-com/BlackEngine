## ADDED Requirements

### Requirement: Play a deterministic duel
The sample SHALL run movement, attacks, enemy retaliation and invulnerable dodge from discrete actions in a fixed tick loop.

#### Scenario: Replay
- **WHEN** identical tick inputs are replayed
- **THEN** the resulting simulation hashes agree and presentation settings do not alter them

#### Scenario: Time effects
- **WHEN** a hit stops the world, global dilation slows it or the enemy enters the local field
- **THEN** the outer clock and input continue, global effects apply to both fighters and the stationary local field only dilates an enemy inside its radius

### Requirement: Author the dodge follow-up window
The player SHALL load the dodge attack buffer from a GUID-backed combat asset in the existing WAL1 group. Values SHALL be integers from 1 to 20 inclusive, in player world steps. Default 20 SHALL preserve the historical combat hashes.

#### Scenario: Preview and reject a bad edit
- **WHEN** the existing Agent CLI batch changes dodgeBufferTicks to 6 and a developer applies its preview digest
- **THEN** the installed index SHALL select the validated window on the next launch
- **AND** out-of-range edits SHALL leave the selected index, catalog and source objects unchanged

#### Scenario: Check the boundary in a playable candidate
- **WHEN** dodge starts at step 1 with the six-step buffer and an attack is pressed at step 11 or 12
- **THEN** step 17 SHALL reject the former and start the rising cut for the latter
- **AND** an attack after landing SHALL remain a normal slash
- **AND** loading the historical 480-tick tape SHALL use its fixed original values regardless of the installed window

### Requirement: Align attack contact and pose
The player SHALL read GUID-backed PlayerStrike v1 or v2 with integer strikeOffsetTicks from 1 through 22. Offset zero SHALL denote the start of the 24-step action. The player and all targets SHALL use integer world steps for contact and recovery. The ordinary swing and rising cut SHALL map the event to the original contact pose without changing simulation time.

#### Scenario: Delay contact
- **WHEN** a dodge starts at step 1, the rising cut starts at 17 and the previewed offset changes from 6 to 9
- **THEN** the attack SHALL test contact once at step 26 instead of 23 and permit cancellation only on a later world step
- **AND** hitstop SHALL hold the pose without repeating damage
- **AND** enemy-local time SHALL NOT delay player contact

#### Scenario: Preserve prior data
- **WHEN** a batch supplies 0 or 23
- **THEN** the CLI SHALL reject it before modifying the source or installed group
- **AND** the original 480-tick replay SHALL retain offset 6 irrespective of the installed player asset

### Requirement: Independently schedule the second contact and recovery
PlayerStrike v2 SHALL supply secondOffsetTicks, cancelOpenTicks and cancelCloseTicks. A zero second offset SHALL disable the second contact. Zero open SHALL follow the final contact by one step. Both bounds SHALL be inclusive. A v1 object SHALL retain single contact with automatic opening and closing at 23.

#### Scenario: Two contacts and a buffered dodge
- **WHEN** an attack starts on world step 33 with offsets 6 and 12, recovery 15 through 18 and both contacts land
- **THEN** damage SHALL occur once per eligible target at world steps 39 and 45 even across hitstop
- **AND** a dodge buffered during the second freeze SHALL cancel at world step 48 if available
- **AND** a dodge at world step 51 SHALL still cancel while a press at 52 SHALL wait for idle at 57
- **AND** only the visual sampler SHALL retime the poses to reference frames 6 and 16

#### Scenario: Reject an ambiguous timeline
- **WHEN** the contacts coincide, recovery overlaps contact, closes before it opens or exceeds step 23
- **THEN** the batch SHALL leave the source, catalog and installed combat objects unchanged
- **AND** the original replay SHALL retain its single contact and original cancellation behavior

### Requirement: Separate hit visuals
The player SHALL draw a configurable monochrome pulse on damage before drawing the interface.

#### Scenario: Disabled feedback
- **WHEN** strength is zero or the short pulse has expired
- **THEN** the underlying picture is unchanged

#### Scenario: Measured native session
- **WHEN** a bounded replay is requested
- **THEN** the player presents a 3D duel, exports evidence and reports measured frame intervals independently from simulated ticks

#### Scenario: Optional skinned sash and floor shadow
- **WHEN** the native duel plays the cancel tape with the optional visual mode enabled
- **THEN** the two-joint sash SHALL follow the actor clock and the floor shadow SHALL follow the posed mesh
- **AND** the original combat trace SHALL be preserved
- **AND** the comparison SHALL collect camera and visibility evidence outside timed intervals

#### Scenario: Buffered dodge into a rising cut
- **WHEN** the optional counter player consumes an attack immediately after the last dodge world step
- **THEN** the attack SHALL start from the planted dodge pose and preserve the default 480-tick combat trace
- **AND** the character, blade and sash SHALL hold their submitted positions across hitstop while global and local dilation overlap
- **AND** at zero flash strength the final picture SHALL match the expired pulse while retaining the hit indicator
- **AND** a near-wall test SHALL compare visible geometry to the same two actors without the occluder, keeping at least 90 percent of each actor's visible pixels
- **AND** the native comparison SHALL keep walls, shadow and sash enabled for both poses and exclude pixel probes from timed frames

#### Scenario: Short tap during hitstop or local dilation
- **WHEN** a directional dodge and a short attack enter the session before the next fixed step
- **THEN** the attack SHALL survive release and the remaining frozen ticks without a duplicate press
- **AND** a local field SHALL slow the enemy without delaying the player's linked attack
- **AND** at zero pulse strength the native hit marker SHALL shrink from 216 to 108 to zero pixels over 200 visual milliseconds at 1280×720
- **AND** each player's step SHALL match a separate combat reference for that input sequence

#### Scenario: Three active enemies
- **WHEN** the standard and linked actions play the same three-enemy track with planar shadow and sash enabled
- **THEN** their full encounter digests SHALL agree at tick 480 and at tick 600
- **AND** the comparison SHALL report whole CPU intervals, budget overruns and dropped simulation steps separately from physical refresh

#### Scenario: Attribute a late host interval
- **WHEN** a three-enemy profile has recorded the original ordered stage times
- **THEN** each measured frame SHALL contribute once to the group at or below 8330 microseconds or to the group above that limit
- **AND** time beyond the limit SHALL be partitioned at the CPU present boundary without double counting
- **AND** window-order lookup time SHALL be accounted for within the foreground check on the same frame

#### Scenario: Isolate early submission
- **WHEN** the optional early submission trial is requested
- **THEN** the native player SHALL keep the swap policy, simulation, quality and HUD order unchanged across ABBA blocks
- **AND** only B SHALL request an extra flush between post processing and HUD drawing
- **AND** an untimed comparison SHALL reject changed keyframe RGB values, changed combat checkpoints or dropped steps

### Requirement: Relocatable original duel
The ordinary native player SHALL open its authored combat group and original backdrop from one runtime content root on the supported AppKit host. The launcher SHALL use the candidate directory as its working directory or explicitly select it as the Wang filesystem root.

#### Scenario: Start a clean local candidate
- **WHEN** the strictly checked player, backdrop, combat index and three referenced objects are moved into a new directory and launched from an empty working directory without a Wang package cache
- **THEN** the player SHALL validate all shipped combat objects and finish the standard 480-tick cancel tape without a dropped tick
- **AND** the off setting SHALL suppress every pulse and the final HUD SHALL show 216, 108 and zero amber pixels per row at 0, 100 and 200 visual milliseconds after each hit
- **AND** a missing combat index or backdrop SHALL be diagnosed without consulting a different project's working directory
- **AND** the development replay SHALL remain usable from the source directory without an installed combat group

### Requirement: A persistent player flash setting
Ordinary play, rigged play and the counter variant SHALL open a playable menu offering off, half and full hit flash. The setting SHALL only change presentation.

#### Scenario: Pick a strength and return
- **WHEN** a player explicitly selects a strength, enters the duel, returns to the menu and relaunches
- **THEN** combat and the menu SHALL use the saved choice, with simulation suspended while the menu is open
- **AND** a held key SHALL NOT trigger a second toggle or immediately quit on return

#### Scenario: Unavailable preferences
- **WHEN** the settings file is absent, malformed or from an unknown version
- **THEN** the player SHALL start with flash off and leave the file untouched until an explicit choice
- **AND** a failed save SHALL be visible to the player and replay SHALL neither load nor update the setting
