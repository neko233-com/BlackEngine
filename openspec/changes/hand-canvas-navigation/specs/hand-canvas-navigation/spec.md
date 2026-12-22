## ADDED Requirements
### Requirement: Navigate card shelves with one event model
The sample SHALL preserve item identity across purchase, equip and play, and keep all interactive slots inside the safe area.
#### Scenario: Two ways to equip
- **WHEN** a keyboard action or a pointer drop moves an inventory item to the same free hand slot
- **THEN** both paths produce the same inventory, focus, balance and item identity
#### Scenario: Cancel an active drag
- **WHEN** the viewport changes, focus is lost, or a non-owning pointer releases
- **THEN** no transaction is committed by that event or a stale release after cancellation
#### Scenario: Render order
- **WHEN** adjacent hand cards overlap
- **THEN** a press selects the last drawn card covering the coordinate

#### Scenario: Pixel boundary on an overlapping hand
- **WHEN** an integer pointer coordinate falls on the first drawn column of a card with a fractional Canvas origin
- **THEN** the topmost visible card owns the press, and its first excluded column never counts as a hit on that card

#### Scenario: Confirm across focus and viewport changes
- **WHEN** Return or keypad Enter remains held through a drag, loss of focus or viewport change
- **THEN** no repeat activates a second item until the combined confirm action has been released and pressed again

#### Scenario: Relayout without changing the framebuffer size
- **WHEN** safe insets change during a drag
- **THEN** the host releases capture, retains the selected item, rejects the stale release and recomputes both visible pixels and hit regions
- **AND** the status and row labels use the same safe area and wide layout decision as the cards

#### Scenario: Repeated press during capture
- **WHEN** a pointer captures a hand card, repeats the press over a shop card and releases over an empty bag slot
- **THEN** the original hand card SHALL remain the source and no purchase SHALL occur
- **AND** a subsequent fresh press and release SHALL be independent of that gesture

#### Scenario: Independent anchor values
- **WHEN** a layout reuses one vector for several RectTransform inputs
- **THEN** each stored coordinate pair SHALL retain its own value when another input or field changes

#### Scenario: Native UHD readback
- **WHEN** the probe requests 3840×2160
- **THEN** it SHALL reject an undersized host window and verify all four drawable corners, the selected card edge and unchanged pixels after focus returns

### Requirement: Inspect an item without a transaction
The sample SHALL allow inspection of a focused item without changing selection, inventory or gold.

#### Scenario: Modal input
- **WHEN** Space or I opens a nonempty slot and the player presses a navigation or transaction key before closing the view
- **THEN** the board SHALL remain unchanged and closing clicks or held confirmation keys SHALL NOT activate a slot

#### Scenario: Interrupted input
- **WHEN** a drag owns the pointer or focus is on an empty slot
- **THEN** inspection SHALL NOT start
- **AND** a focus or viewport change SHALL close any open view

#### Scenario: Local motion
- **WHEN** each of the four paintings is inspected at HD and 4K
- **THEN** the subject SHALL show local movement and its sampled pixels SHALL repeat at six seconds
- **AND** the surrounding frame and stationary control region SHALL remain unchanged between zero and one second

#### Scenario: Animate stacked hand cards
- **WHEN** the eight occupied hand slots advance by one second with the same input state
- **THEN** every exposed illustration SHALL change within its visible bounds and other pixels SHALL stay fixed
- **AND** the full board SHALL repeat at six seconds with unchanged selection, currency and inventory

#### Scenario: Reduce aliasing on small cards
- **WHEN** the native player reduces each 625-pixel painting to its hand slot size at HD and 4K
- **THEN** the static base SHALL have lower mean absolute RGB8 error than a single linear sample against a per-pixel area reference for each of the four tiles
- **AND** the hand SHALL retain its motion boundaries and loop while the shop, inventory and focus preview remain stationary

#### Scenario: Inspect a layered portrait
- **WHEN** the TIDE dial and articulated jewel are enabled at the same timestamp
- **THEN** their visible regions SHALL change without painting over the protected hat and face samples
- **AND** magnified texture samples SHALL stay within the current source tile

#### Scenario: Complete a closing gesture
- **WHEN** the host repeats the left press that closed inspection before the matching release
- **THEN** the board SHALL ignore the repeated press and accept a fresh click after release
- **AND** focus loss or a viewport change SHALL cancel the pending gesture even if release is lost

#### Scenario: Inspect the eclipse
- **WHEN** the player inspects ECLIPSE at HD and 4K
- **THEN** the articulated moth SHALL have distinguishable folded and spread wing phases and the rear orbit SHALL leave the visor and beak samples unchanged
- **AND** the engraved scales SHALL be suppressed at HD and resolved on the 1250-pixel close-up
- **AND** the entire close-up SHALL repeat after six seconds

#### Scenario: Keep a closing press exclusive
- **WHEN** a left press dismisses inspection and keyboard events arrive before its release
- **THEN** navigation, inspection, confirmation and reset SHALL remain blocked through release
- **AND** a fresh gesture after release SHALL work

#### Scenario: Inspect the solar koi
- **WHEN** the player opens SOLAR at HD and 4K
- **THEN** a separately drawn koi SHALL articulate above the water and disappear behind the painted crest without covering the dragon's face
- **AND** fine scale engraving SHALL resolve only on the magnified close-up and the full composition SHALL repeat after six seconds
