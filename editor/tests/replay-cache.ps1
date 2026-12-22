#requires -Version 7.7
# Actual staged closure. Synthetic binary payloads are never executed.
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
Set-StrictMode -Version Latest
. "$PSScriptRoot/../../scripts/guard.ps1"
. "$PSScriptRoot/../tools/replay-cache.ps1"
$editor=(Get-Item "$PSScriptRoot/..").FullName
$outer=New-BeRunCache
try {
    # Keep quota and corruption cases away from existing editor entries.
    $base=$outer.FullName
    $store=[IO.Directory]::CreateDirectory("$base/slots").FullName
    & {
    function Get-BeCacheRoot { return $store }
    & "$editor/tools/stage-canvas.ps1" -Destination $base
    Copy-BeReplayInputs $base $editor
    foreach ($name in 'app/src','gui/src','bin') { [void][IO.Directory]::CreateDirectory("$base/$name") }
    $manifest=[IO.File]::ReadAllText("$base/inputs/editor/wang.toml")
    [IO.File]::WriteAllText("$base/app/wang.toml",(ConvertTo-BeGuiPath -Manifest $manifest -Path '../gui'))
    [IO.File]::WriteAllText("$base/gui/wang.toml",'entry = "src/Gui.wang"')
    $fixture="$editor/tests/headless"
    Copy-Item -LiteralPath "$fixture/contract/Gui.wang","$fixture/Backend.wang" -Destination "$base/gui/src"
    Get-ChildItem "$editor/src" -Filter '*.wang' -File | Copy-Item -Destination "$base/app/src"
    foreach ($name in 'replay','pointer','view_projection','layout_dialog') {
        Copy-Item -LiteralPath "$fixture/$name.wang" -Destination $base
    }
    New-BeReplayStage $base
    $compiler="$base/fixture-compiler"
    [IO.File]::WriteAllText($compiler,'compiler')
    $key=Get-BeReplayKey $base $compiler
    if ($key -cnotmatch '^[0-9A-F]{64}$') { throw 'Incomplete fixture closure' }
    $inputs='app/src/main.wang','recording/src/main.wang','app/wang.toml','gui/src/Backend.wang',
        'packages/vfx/src/Vfx.wang','src/lib/Spine43.wang','packages/damage-motion/src/Lib.wang',
        'inputs/editor/tools/test-editor-contract.ps1','fixture-compiler'
    foreach ($name in $inputs) {
        $path="$base/$name"
        $original=[IO.File]::ReadAllBytes($path)
        [IO.File]::AppendAllText($path,' ')
        if ((Get-BeReplayKey $base $compiler) -ceq $key) { throw "Missing key input $name" }
        [IO.File]::WriteAllBytes($path,$original)
    }
    if ((Get-BeReplayKey $base $compiler) -cne $key) { throw 'Unstable key' }
    $driver="$base/recording/src/main.wang"
    $original=[IO.File]::ReadAllBytes($driver)
    [IO.File]::AppendAllText($driver,([Environment]::NewLine+'import "../../../outside.wang" as outside;'))
    if (Get-BeReplayKey $base $compiler) { throw 'Accepted import outside stage' }
    [IO.File]::WriteAllBytes($driver,$original)
    $target="$base/bin/EditorReplay.exe"
    [IO.File]::WriteAllText($target,'trusted fixture')
    if (!(Save-BeReplayCopy $base $key)) { throw 'No entry saved' }
    [IO.File]::Delete($target)
    $entry=@(Get-BeReplayEntries)[0].FullName
    if ([IO.Path]::GetDirectoryName($entry) -cne $store) { throw 'Fixture isolation failed' }
    $lock=[IO.File]::Open("$entry/.be-owner",'Open','Read','None')
    try { if (Open-BeReplayCopy $base $key) { throw 'Reused busy entry' } }
    finally { $lock.Dispose() }
    [IO.Directory]::SetLastWriteTimeUtc($entry,[DateTime]::UtcNow.AddHours(-25))
    if (Open-BeReplayCopy $base $key) { throw 'Reused expired entry' }
    [IO.Directory]::SetLastWriteTimeUtc($entry,[DateTime]::UtcNow)
    $marker=[IO.File]::ReadAllBytes("$entry/.be-owner")
    [IO.File]::WriteAllText("$entry/.be-owner",'x'*$marker.Length)
    if (Open-BeReplayCopy $base $key) { throw 'Accepted wrong owner' }
    [IO.File]::WriteAllBytes("$entry/.be-owner",$marker)
    if (Open-BeReplayCopy $base ('0'*64)) { throw 'Accepted different key' }
    $reader=Open-BeReplayCopy $base $key
    if (!$reader) { throw 'No replay hit' }
    try {
        if ($reader.Name -ne [IO.Path]::GetFullPath($target) -or [IO.File]::ReadAllText($target) -cne 'trusted fixture') {
            throw 'Incorrect destination or bytes'
        }
    } finally { $reader.Dispose() }
    [IO.File]::Delete($target)
    [IO.File]::WriteAllText("$entry/EditorReplay.exe",'changed')
    if ((Open-BeReplayCopy $base $key) -or [IO.File]::Exists($target)) { throw 'Corrupt copy survived' }
    $forged=(Get-FileHash -LiteralPath "$entry/EditorReplay.exe").Hash
    [IO.File]::WriteAllText("$entry/layout-replay.dpapi","${key}:$forged")
    if (Open-BeReplayCopy $base $key) { throw 'Accepted unprotected metadata' }
    [IO.File]::WriteAllText($target,'rebuilt')
    foreach ($id in '1','2','3') { [void](Save-BeReplayCopy $base ($id*64)) }
    if (@(Get-BeReplayEntries).Count -ne 2) { throw 'Replay cache quota exceeded' }
    @{ok=$true;keyInputs=$inputs.Count;quota=2;executed=$false} | ConvertTo-Json -Compress
    }
} finally {
    Close-BeRunCache $outer
}
