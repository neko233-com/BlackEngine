# Editor scene contract

The original `EditorYaml.test.wang` is owned by this dedicated test project.
It is not duplicated: the engine command continues to resolve the unique
test file by name, with the project directory declaring its own pinned Wang
toolchain and no third-party dependencies. Imports link the real engine
source directly. This keeps editor scene tests independent of the old shared
library test manifest and its retired dependency aliases.

From the BlackEngine root:

```sh
CWANG=0 wang run tools/be.wang -- test EditorYaml:InvalidSceneTextPreservesLiveEditingState EditorYaml:LoadTextAutoDetectsBothFormats
```

The focused scope is headless scene editing state and line/YAML admission,
not GUI, renderer, device or packaging qualification. The separate shared
library manifest and its existing lock remain unchanged pending exact
canonical dependency migration.

## Scoped verification

Official Mac ARM64 Wang 1.0.11 (CWANG=0) strict ownership: 57 modules,
1767 functions, 200 structs. The two named scene-text cases plus the two existing YAML and line-format
disk roundtrips passed Source VM 4/4 and native 4/4 through the engine entry.
Only the four new owned disk fixtures were removed after verification. The local source closure
uses canonical FileSystem and PascalCase import aliases; imported file
paths, public declarations and existing lock files were not changed. The
legacy shared-library test manifest and its lock remain separately held.
No WBC, complete editor suite, installed package or other-platform claim.

In-memory replacement now offers `EditorTryLoadText` (boolean admission);
the existing void `EditorLoadText` safely delegates. Rejected scene text
leaves the scene document, selection, history, camera components and
dirty state unchanged; it only records an error. Accepted text keeps
existing content detection and scene replacement behavior.
