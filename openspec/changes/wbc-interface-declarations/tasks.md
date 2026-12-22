## 1. Reader and evidence

- [x] 1.1 Capture real declaration and missing-implementation controls and reproduce the original false rejection.
- [x] 1.2 Validate metadata, program and code, and preserve compatibility for existing zero-declaration receipts.
- [x] 1.3 Check targeted strict, VM and native tests and exercise real WBC dispatch and blocked controls.
- [x] 1.4 Stage the two exact policy entries through PlayerGeometry, read back the receipt, and reject updates that restore a trimmed module.

## Evidence and limits

- The [original focused run](design.md#focused-verification) recorded 8 reader tests, 8 evidence tests, 12 inventory tests and 2 selected catalog tests per backend (host VM and native). The real WBC virtual call returned 11.
- [InterfaceSlotCountsOnlyConcreteMethods](../../../tests/ModuleEvidence.test.wang) expects 2 executable methods, 1 declaration and 0 unresolved slots. Removing the concrete body keeps 1 declaration and leaves `Main.wang::Lamp.Value` unresolved. The declaration-only control reports `empty_wbc`. The extern control has no declaration and fails the pack count check.
- [VerifiedDeclarationCountIsOptionalOnlyAtZero](../../../tests/ModuleInventory.test.wang) checks that a zero count preserves the old receipt, a changed count blocks the candidate with `declarations_changed` and a mismatched receipt fails even with a recomputed inventory digest.
- The [PlayerGeometry sample](../../../docs/player-modules.md#可选库随导入关系裁切) with Occlusion and RenderGraph recorded 5 modules, 51 executable methods and 6 declarations. Host interface callbacks used a test backend. The [separate package checks](../../../docs/player-modules.md#独立包的-wbc-复验) exercise archive inspection and program execution, without rerunning the interface test matrix or certifying GPU dispatch.
- The [four-package Player sample](../../../docs/player-modules.md#四库进入-player-的实际对照) additionally exercised an indirect RenderGraph dependency from SRP. The medium receipt reported 3 declarations separately from 249 executable methods, passed readback and contained exactly eight reviewed vendor files. High omitted the whole optional group.
