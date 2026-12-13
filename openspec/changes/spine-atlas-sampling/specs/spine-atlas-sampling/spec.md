## ADDED Requirements

### Requirement: Bounded skeleton data
The package SHALL offer a bounded 4.3 JSON loader that fails with an error and an empty skeleton on invalid or excessive input, without requiring changes to trusted callers.

#### Scenario: Reject unsafe input before sampling
- **WHEN** input exceeds byte, structural, numeric or timeline limits
- **THEN** loading fails without exhausting the stack, overflowing numeric parsing or entering unbounded loops

### Requirement: Single-page atlas
The package SHALL parse one local PNG page with modern bounds and identity offsets or legacy xy/size and identity orig/offset.

#### Scenario: Reject bad or unsupported packing
- **WHEN** a page path is unsafe, pages are multiple, or a region is duplicate, rotated, trimmed or outside the page
- **THEN** the sheet is invalid and contains no usable page or rectangles

### Requirement: Setup-relative bone timelines
The bounded loader SHALL preserve setup-relative key values through serialization and sampling. Translation, rotation and shear offsets default to zero; scale factors default to one. The trusted loader SHALL keep legacy absolute local sampling.

#### Scenario: Delayed and layered channels
- **WHEN** a non-identity setup pose is sampled before a channel starts or a higher track lacks that channel
- **THEN** the channel keeps its setup or lower-track pose; active tracks blend toward setup plus interpolated offsets or setup times interpolated scale

### Requirement: Ordered region quads
Sampling SHALL combine current bone and attachment transforms, atlas path mapping and multiplicative slot and attachment colors.

#### Scenario: Animated region
- **WHEN** an animation moves or rotates an attached bone
- **THEN** ordered quads expose source pixel bounds, RGB and alpha, world center and signed right/up half-axes, skipping slots without attachments

#### Scenario: Broken binding
- **WHEN** a named attachment or its atlas region cannot be resolved
- **THEN** sampling returns an error and no partial batch
