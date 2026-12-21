## 1. HandWindow

- [x] 1.1 Implement New, Draw and Release using preallocated sprite resources.
- [x] 1.2 Differentiate the eight elements by shape, colour and trajectory.

- [x] 1.3 Bind subject-specific highlights to the two source sheets and compare ten regions against unlit HD art.

## 2. Regression

- [x] 2.1 Verify GPU readback, animation, static replay and GL state restoration on macOS.
- [x] 2.2 Validate this change with OpenSpec strict mode.
- [ ] 2.3 Verify the same probe on Windows and Linux.

## Reproduction

Use the HandWindow checkout with its verified wang-gui v0.3.3 cache. Run from BlackEngine. The optional --art pass reads the two HandWindow illustration sheets. Omit it for the neutral-plate regression.

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$prior = $env:WANG_HOME
Push-Location ../BlackEngine-template-CardBattle/examples/HandWindow
try {
    $env:WANG_HOME = (Resolve-Path build/wang-home).Path
    Invoke-BeProcess $w @('test','tests/Enchant.test.wang','--strict') 60
    Invoke-BeProcess $w @('test','tests/Enchant.test.wang','--native','--strict') 60
    Invoke-BeProcess $w @('build-bin','tests/EnchantProbe.wang','--backend','native','--no-plugins','-o','build/fx-test') 90
    $name = if ($IsWindows) { 'starfall-hand-window.exe' } else { 'starfall-hand-window' }
    Invoke-BeProcess (Resolve-Path "build/fx-test/$name").Path @('--art') 60
} finally {
    Pop-Location
    $env:WANG_HOME = $prior
}
```

## Evidence

macOS Apple M4, Wang native, OpenGL 1280×720. All 8 neutral card regions changed over time and matched the expected colour ordering. The 1280 ms frame and its replay had CRC32 3575976002. The 1930 ms frame had CRC32 3725409613. Blank plates before initialization of the animation pass and after double release matched at CRC32 730036576. Readback checks restored texture binding, GL_REPLACE, blend factors, blend enable and colour array enable. The optional art run compared ten 9×9 landmark regions against a second GPU readback with no overlay. All ten gained light. See build/fx-test/elements.png, tilt.png, illustrations.png (CRC32 1946977008) and unlit.png (CRC32 3584644238). The isolated staging tests passed 3/3 on both VM and native. Standalone wang check is blocked by ownership violations in the pinned GUI dependency. No non-macOS device evidence.
