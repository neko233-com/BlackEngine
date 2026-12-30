# Bounded large-world GI clipmap spatial manifest

Pure Wang RealtimeGiClipmap is a camera-anchored spatial identity planner,
not an additional voxel representation, solver or GPU/cache provider. At
each of 1..4 levels, a fixed 8-cell tile expands in base-world cells by
2^level. Active cube side2..8 tiles; caller maxActiveTiles and process cap
2048. Signed integer camera base-cell coordinates within ±2^60 form an
absolute tile coordinate by floor division (negative coordinates correctly
round toward minus infinity), then center the bounded active cube.
Identity is exact (level,x,y,z) rather than a hashed/packed key.

The private Tracker owns only three anchor scalars per level and monotonic
revision. Preview computes exact overlap and entering/exiting counts, checks
expected current revision and explicit entering budget before constructing
a small plan, does not mutate state. Commit recomputes from the exact camera
and expected revision, not trusting a supplied mutable plan, and publishes
all level anchors in one synchronous step. Stale revision, failed budget,
invalid camera or forged envelope refuse. Unchanged anchor: zero entering/
exiting and unchanged revision, retaining all active tiles. No world-sized
arrays, no per-tile storage and no complete scene walk to determine camera
overlap. Work/storage O(level count).

Each delta returns exact retained half-open overlap and at most six disjoint
entering/exiting slabs: first x lower/upper across the outer cube, then
y lower/upper restricted to retained x, then z lower/upper restricted to
retained x/y. Nonoverlap returns one full slab. Empty slabs have Count0;
caller iterates actual bounded ranges without a per-tile list. Public
constructed descriptors are revalidated before arithmetic; they are not
authorization to access region storage. Caller can stage region payloads
between Preview and Commit, but this planner does not assert that staged
data, resource lifetimes, or radiance boundaries are correct.

Actual official Wang 1.0.11 Apple ARM64 stock0: strict0 (24 functions,
2 modules), Source VM/WBC/native each 4/4. Independent small Python set
difference oracle tests negative and huge coordinate floor behavior
(python3 -I tests/fixtures/RealtimeGiClipmapOracle.py). One level crosses
a tile seam: 16 entering/16 exiting, other levels retained. Diagonal 4³
cube shift: 37 entering/37 exiting/27 retained; all tiny union cells checked
for exact membership without overlap/hole. Extreme ±2^60 logical shift
with four 8³ levels: 2048 enter/exit, no world data allocation, overflow/
forged descriptor and stale/insufficient budget refusal. This is a bounded
geometry proof, not large world rendered throughput.

Raw SHA256 strict deb522ee1f7f053e681f311ad519827178bebce3b97045b81363dda8407172ab;
Source cb642db164aa13975baae25b984cd15cd7184a516c8b52f0ba13e32d88fd7c32;
WBC 7cdb621907bd923c567492ce0981e2b671132706dd2fde0b17b9d82b83efd1ee;
native 119fe199c23f42130f24b0d2f23af08a59ab5c97ab904afc887829100025a8ba;
oracle 7934697e1fb66317b64acd063c1b21eb132a4ad3fbe088ba18154496fa15e705.

Next: private owner-controlled actual region/scene storage with exact version
authority and staged payload commit, dirty tile updates from changed geometry
and lights, region/cross-boundary ray transport and hierarchical radiance
cache. Public Volume fields are mutable, so its staticRevision cannot safely
replace current exact-cell/field witness comparison. This planner deliberately
does not confer such authority. Actual typed stock GPU integration, production
scene budgets, visual stability and frame-time remain separate.
