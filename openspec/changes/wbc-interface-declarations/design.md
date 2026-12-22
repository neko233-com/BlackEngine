## Context

WANGMETA identifies method owners by type ID. Program records identify a function by method ID, module ID, name and register map. WBC code records provide machine-level signatures. Neither the module ID nor the absence of code is sufficient to identify a declaration.

## Goals / Non-Goals

Validate the overlap of the three tables, count only proven interface declarations, and retain the existing evidence, compatibility and empty-archive gates. Dynamic receiver selection and host binding still belong to the runtime.

## Decisions

Read module identities before validating metadata. Check type and method identities, receiver references, virtual flags, ABI and parameter maps. Resolve the non-dense String handle by ID. A module container also has interface kind, so module owners must never consume a declaration slot. A concrete class method can be virtual but must have code to count as implemented.

## Risks / Trade-offs

Program records carry no second owner handle or complete type signature. The reader can verify the metadata receiver and the shared record fields. It cannot prove an actual object will be supplied at runtime. Use a real dispatch sample alongside structural tests.

For the current build-lib format the reader requires the dense module prefix, followed by declared types. Each class lists its implemented interfaces. A per-owner slot list indexes the expected signatures. The concrete receiver and interface receiver differ by design. After checking both receiver handles the reader compares each remaining parameter and the return type byte for byte. Signature comparison has a 16 MiB work budget. Generic interface descriptors and wire tags beyond the supported build-lib subset are rejected.

## Focused verification

The [fixture](../../../tests/WbcInterfaceFixture.wang) preserves the compiler's images and pack receipts for a concrete dispatcher, an unlowered body, a declaration-only library and an extern. The original audit returned `pack_counts` for the working dispatcher. A separate test first reproduced acceptance of an int64 slot with an int32 implementation despite matching local ABI tags. The reader now rejects that mismatch. The compiled VM dispatcher returned 11 for the call that adds seven to four. No installer, online update or native plugin was used.

On macOS arm64 the strict ownership checks covered the four tests below and `src/tools/ModulePack.wang`. Host VM and native each passed 8 reader tests, 8 evidence tests, 12 inventory tests and 2 selected catalog tests. Reproduce from the repository root with the local Wang compiler selected through `WANG_EXE`.

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
Invoke-BeProcess $w @('check','src/tools/ModulePack.wang','--ownership') 75 -SlotWaitSeconds 30
foreach ($name in 'WbcModules','ModuleEvidence','ModuleInventory','OptionalPackages') {
    $file="tests/$name.test.wang"
    Invoke-BeProcess $w @('check',$file,'--ownership') 75 -SlotWaitSeconds 30
    $params=@('test',$file)
    if ($name -eq 'OptionalPackages') { $params+='Player' }
    $params+=@('--strict','-j','1')
    Invoke-BeProcess $w $params 60 -SlotWaitSeconds 30
    Invoke-BeProcess $w ($params+'--native') 60 -SlotWaitSeconds 30
}
```

The [Player staging exercise](../../../docs/optional-packages.md) with the two interface libraries produced 5 modules, 51 methods, 6 declarations and a matching readback digest `42c0ce54db18c23a509f7a2547d0164369901e7a74bd509030140029500f5c5b`. The seven-library import exercise kept 6 declarations and rejected the attempt to restore an excluded PostFX module. These are local build and compatibility checks. The two simulated render interfaces do not exercise the GPU.
