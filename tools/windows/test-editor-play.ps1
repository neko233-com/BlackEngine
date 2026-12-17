#requires -Version 7.5
# Build-only: do not start a Player, load a game DLL or open a user profile.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$tools=Split-Path $PSScriptRoot
$root=Split-Path $tools
. "$PSScriptRoot/preview-backend.ps1"
function Reject([scriptblock]$Command,[string]$Reason) {
    try { & $Command } catch {
        if ($_.Exception.Message -like "$Reason*") { return }
        throw
    }
    throw "Expected rejection: $Reason"
}
Reject { & "$tools/live-graph.ps1" -EditorPlay -Project absent -Launch } 'EditorPlay requires'
Reject { & "$tools/live-graph.ps1" -EditorPlay -Project absent -WatchCode } 'EditorPlay requires'
Reject { & "$tools/live-graph.ps1" -EditorPlay -Project absent -Launch -WatchCode -Player other } 'EditorPlay requires'
Reject { & "$tools/player.ps1" windows -EditorPlay -PreviewOnly -Project absent } 'EditorPlay requires'
Reject { & "$tools/player.ps1" windows -EditorPlay -WatchCode -Project absent } 'EditorPlay requires'
Reject { & "$PSScriptRoot/build.ps1" -EditorPlay -PreviewOnly } 'EditorPlay requires'
"EditorPlay invalid combinations rejected=6"
foreach ($backend in 'wgl','d3d12') {
    $demo=if ($backend -eq 'wgl') { 'demo3d' } else { 'demo2d' }
    $base=[IO.Directory]::CreateDirectory("$root/build/graph-preview/$([guid]::NewGuid().ToString('N'))").FullName
    $project="$base/副本 Play"
    $native="$base/native"
    "Building $backend $demo in $base"
    & "$tools/templates.ps1" -Action Create -Id $demo -ScenePreset gameplay -Project $project *> "$base/create.log"
    & "$tools/player.ps1" windows -Project $project -PreviewOnly -WatchCode -EditorPlay -GraphicsBackend $backend -OutDir $native *> "$base/build.log"
    $session=Get-Content -LiteralPath "$native/source.json" -Raw | ConvertFrom-Json
    if (!$session.editorPlay) { throw 'Missing EditorPlay generation flag' }
    $exe="$native/LivePlayer.exe"
    $stream=[IO.File]::OpenRead($exe)
    try { Assert-PreviewBackend -Stream $stream -GraphicsBackend $backend }
    finally { $stream.Dispose() }
    $image=[Text.Encoding]::Latin1.GetString([IO.File]::ReadAllBytes($exe))
    foreach ($wide in 'WangGpuDesktop','Local\BlackEngine.Perf.1.','--profile-root','active.bepack','code.ready') {
        if (!$image.Contains([Text.Encoding]::Latin1.GetString([Text.Encoding]::Unicode.GetBytes($wide)))) {
            throw "Missing EditorPlay marker: $wide"
        }
    }
    if (!$image.Contains('BEGameProfileSnapshot')) { throw 'Missing active module profile dispatch' }
    # Modify only the disposable project. The layout stays the same, the save key must change.
    $before=& "$PSScriptRoot/profile-schema.ps1" -Source "$project/src"
    [IO.File]::AppendAllText("$project/src/gameplay.wang",[Environment]::NewLine+'// editor generation one')
    $after=& "$PSScriptRoot/profile-schema.ps1" -Source "$project/src"
    & "$tools/build-reload.ps1" -Project $project -NativeDir $native -Generation 1 *> "$base/reload.log"
    $dll="$native/game-1.dll"
    $sha=(Get-FileHash -LiteralPath $dll).Hash.ToLowerInvariant()
    $module=[Text.Encoding]::Latin1.GetString([IO.File]::ReadAllBytes($dll))
    if ([IO.File]::ReadAllText("$native/code.ready") -cne "BEC1:1:$sha" -or !$module.Contains('BEGameProfileSnapshot') -or
        $before -ceq $after -or !$image.Contains($before) -or !$module.Contains($after) -or
        !$image.Contains($session.schema) -or !$module.Contains($session.schema)) {
        throw 'Expected a published candidate with stable layout and distinct P1 source fingerprints'
    }
    "Compiled $backend $demo LivePlayer.exe + game-1.dll; PE and fingerprints checked (no launch)"
}
