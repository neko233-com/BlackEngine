## ADDED Requirements

### Requirement: Deterministic dense rectangle packing
`AtlasPack` SHALL pack item rectangles with MaxRects Best Short Side Fit, deterministic item ordering and deterministic placement tie-breaks, honoring padding between items and an outer border.

#### Scenario: One page layout stays inside bounds
- **WHEN** four rectangles that fit are packed into a 64x64 page with padding 1 and border 0
- **THEN** `ok` is true, every rectangle lies inside the page, no two padded rectangles overlap, and `usedArea` equals the sum of original item areas

#### Scenario: Input order does not change output
- **WHEN** the same set of items is packed in two different input orders with identical options
- **THEN** both runs produce identical `PackToJson` strings

#### Scenario: Border and padding are preserved
- **WHEN** items are packed with padding 3 and border 4
- **THEN** every rectangle starts at least at the border and adjacent rectangles are separated by at least the padding on one axis

### Requirement: Optional rotation and multi-page spill
`AtlasPack` SHALL rotate items 90 degrees only when `allowRotate` is true, spill items to additional pages up to `maxPages`, and never create an empty page for items larger than a page.

#### Scenario: Rotation disabled leaves item unplaced
- **WHEN** an 8x20 item is packed into a 32x16 page with rotation disabled
- **THEN** the item is listed in `unplacedIds`, no page is created, and `PackFind` returns id -1

#### Scenario: Rotation enabled swaps dimensions
- **WHEN** the same item is packed with rotation enabled
- **THEN** it is placed with `rotated` true and `w` 20, `h` 8

#### Scenario: Overflow spills to next page
- **WHEN** five 8x8 items are packed into 16x16 pages with `maxPages` 2 and then with 1
- **THEN** with 2 pages all five are placed across two pages, and with 1 page the fifth item is unplaced

#### Scenario: Oversized item does not consume a page
- **WHEN** a 100x10 item and an 8x8 item are packed into 16x16 pages with `maxPages` 3
- **THEN** `pageCount` is 1, the 8x8 item is placed and the oversized item is unplaced

### Requirement: Pack validation and manifest
`AtlasPack` SHALL validate options and items, return a structured error code on failure, and emit a deterministic JSON manifest describing pages, sprites and unplaced ids.

#### Scenario: Invalid options and duplicate ids are rejected
- **WHEN** page size is 0, padding or border is negative, `maxPages` is 0, border exceeds half the page, an item has zero width, or two items share an id
- **THEN** `ok` is false and `error` is respectively `invalid_page_size`, `invalid_padding`, `invalid_border`, `invalid_max_pages`, `border_too_large`, `invalid_item` or `duplicate_id`

#### Scenario: JSON manifest is stable
- **WHEN** `PackToJson` is called twice on the same result
- **THEN** both strings are equal and contain version, page dimensions, per-sprite rects with `rotated`, and an `unplaced` array

#### Scenario: Large mixed set stays separated
- **WHEN** 120 mixed-size items are packed into 256x256 pages with padding 2, border 2 and rotation enabled
- **THEN** all 120 are placed within 4 pages, no same-page rectangles overlap, and utilization is within (0, 1]

### Requirement: Page composition and Spine atlas export
`AtlasImage` SHALL compose packed rectangles from RGBA sprite bitmaps into transparent page buffers, encode RGBA PNG bytes, and emit Spine 4.x atlas text accepted by `Spine43.AtlasLoad` or a structured error.

#### Scenario: Compose RGBA pixels into pages
- **WHEN** packed rectangles are composed with matching RGBA sprite bitmaps across one or more pages
- **THEN** each rectangle's pixels appear at its page coordinates, untouched background stays transparent, and repeated runs produce identical page bytes

#### Scenario: Rotated sprite mapping
- **WHEN** a rectangle is packed rotated into a page too narrow for the unrotated sprite
- **THEN** the composed page stores the sprite rotated 90 degrees clockwise with dest(dx, dy) = src(sy, sh - 1 - dx)

#### Scenario: Compose rejects invalid input
- **WHEN** the pack result is invalid, a sprite is missing, duplicated, has wrong byte length, or wrong dimensions
- **THEN** `Compose` returns `ok=false` with the matching error code such as `missing_source:<id>` or `size_mismatch:<id>`

#### Scenario: Spine atlas text round trip
- **WHEN** an unrotated single-page pack is exported with `SpineAtlasText` and parsed by `Spine43.AtlasLoad`
- **THEN** the sheet is valid with the page name, page size and `s<id>` region bounds equal to the packed rectangles

#### Scenario: Unsupported atlas text rejected
- **WHEN** the pack has rotated rectangles, empty results, mismatched page names, unsafe page names or page sides above 8192
- **THEN** `SpineAtlasText` returns `ok=false` with the matching error code (`rotated_region_unsupported:<id>`, `empty`, `page_name_count`, `unsafe_page_name`, `page_exceeds_spine_limit`)

#### Scenario: RGBA PNG page header
- **WHEN** a composed page is encoded with `PagePng`
- **THEN** the bytes start with the PNG signature and IHDR reports bit depth 8 and color type 6 with the page dimensions
