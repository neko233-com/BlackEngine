## ADDED Requirements

### Requirement: Strict inherited activation
Every 3D be.scene/1 node SHALL accept an optional boolean active defaulting to true. Readers SHALL validate inactive nodes, retain their local state and compute effective activation as the conjunction of every ancestor and the node itself.

#### Scenario: Inactive empty ancestor
- **WHEN** a child is locally enabled below an inactive empty node
- **THEN** local and world readers report active true and activeInHierarchy false without rewriting source

#### Scenario: Invalid metadata
- **WHEN** a node contains a nonboolean active, injected activeInHierarchy or invalid transform under a disabled branch
- **THEN** the scene is rejected

### Requirement: Active-only output
Scene cooking, actor/model queries, player, Live and signed bundle output SHALL use only effectively active geometry. Inactive GLB dependencies MUST still be tracked and their referenced mesh layouts validated during cooking.

#### Scenario: Mixed primitive and imported models
- **WHEN** a disabled subtree is followed by active geometry
- **THEN** cooked bytes match a scene with the subtree removed and no inactive material or actor slot is required

#### Scenario: No active geometry
- **WHEN** a scene contains only empty and effectively inactive nodes
- **THEN** reading succeeds but cooking and publishing fail without replacing previous output

#### Scenario: First frame in a hardware WebGPU player
- **WHEN** a disabled parent suppresses one visible cube beside a separate enabled cube
- **THEN** the packaged WebGPU draw omits that cube and its pixels, retains the enabled cube, and matches the enabled control outside the disabled cube's projected bounds
