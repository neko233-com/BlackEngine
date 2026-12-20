#requires -Version 7.7
param([switch]$Live,[switch]$Sprites,[switch]$CodeLive,[string]$Engine="$PSScriptRoot/..",[string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
if ($Live -and $CodeLive) {throw 'Choose either Live or CodeLive'}
. "$PSScriptRoot/tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$prior=$env:WANG_EXE
$env:WANG_EXE=$Wang
function Check([int]$Code=0) {if ($LASTEXITCODE -ne $Code){throw "Expected $Code, got $LASTEXITCODE"}}
Push-Location -LiteralPath $PSScriptRoot
try {
    & "$PSScriptRoot/build.ps1" -Wang $Wang
    $exe=(Get-Item dist/BlackEngine-Editor.exe).FullName
    Invoke-BeProcess $Wang @('test','tests','--strict','-j','4') 900
    Invoke-BeProcess $Wang @('test','tests','--strict','-j','4','--native') 900
    $out=[IO.Directory]::CreateDirectory("$PSScriptRoot/build/gameplay-$([guid]::NewGuid().ToString('N'))").FullName
    "Gameplay evidence: $out"
    $project=$Sprites ? "$out/星海 Sprites" : "$out/星海 Gameplay"
    $demo=$Sprites ? 'demo2d' : 'demo3d'
    & "$Engine/tools/templates.ps1" -Action Create -Id $demo -ScenePreset gameplay -Project $project
    Check
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    $scene="$project/assets/main.scene"
    $source=[IO.File]::ReadAllText($scene)
    $row=& $exe --project $project --inspect scene --node 1 | ConvertFrom-Json
    Check
    $files=@($scene,"$project/assets/game.graph.json","$project/game.settings.json","$project/src/gameplay.wang")
    $before=(Get-FileHash -LiteralPath $files).Hash -join ':'
    if ($Sprites) {
        if ($row.value.mesh -ne 'cube' -or $row.value.actor) { throw 'Unexpected tooling scene' }
    } else {
        if ($row.value.actor -ne 1 -or $row.value.meshIndex -ne 4) {throw 'Missing actor or mesh index'}
        $changed=& $exe --project $project --patch scene --node 1 --actor 16 --expect $row.revision | ConvertFrom-Json
        Check
        $lines=$source.Split([char]10)
        $target=@($lines|Where-Object { $_.Contains('"id":1,') })
        if ($target.Count -ne 1 -or $changed.value.actor -ne 16 -or
            [IO.File]::ReadAllText($scene) -cne $source.Replace($target[0],$target[0].Replace('"actor":1','"actor":16'))){
            throw 'Actor patch changed unrelated bytes'
        }
        & $exe --project $project --patch scene --node 1 --actor 2 --expect $row.revision | Out-Host
        Check 3
        & $exe --project $project --patch scene --node 1 --actor 17 --expect $changed.revision | Out-Host
        Check 2
        & $exe --project $project --patch scene --node 1 --actor 1 --expect $changed.revision | Out-Host
        Check
        if ((Get-FileHash -LiteralPath $scene).Hash -ne $row.revision) {throw 'Unexpected write'}
    }
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Ui.wang' -OutDir "$out/bin" -Root $PSScriptRoot -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    $argv=@($project,$Engine,$out,'gameplay')
    if ($Sprites) {$argv[3]='sprites'}
    if ($Live) {$argv+='live'}
    if ($CodeLive) {$argv[3]='code'}
    & "$out/bin/BlackEngine-Editor.exe" @argv | Tee-Object -FilePath "$out/events.log"
    Check
    if (!(Select-String -LiteralPath "$out/events.log" -SimpleMatch 'Editor smoke PASS')) {throw 'Incomplete UI run'}
    if ($CodeLive -and !(Select-String -LiteralPath "$out/events.log" -SimpleMatch 'Trusted code session PASS')) {throw 'Missing code watcher acknowledgement'}
    if (!$CodeLive -and (Select-String -LiteralPath "$out/events.log" -SimpleMatch 'code-watch pid=')) {throw 'Unexpected code watcher'}
    if ($Live -and !(Select-String -LiteralPath "$out/events.log" -SimpleMatch 'Live speed + palette + undo PASS')) {
        throw 'Missing Live game settings verification'
    }
    if ((Get-FileHash -LiteralPath $files).Hash -join ':' -ne $before) { throw 'Project files changed' }
    if ((Get-FileHash -LiteralPath $scene).Hash -ne $row.revision) {throw 'Scene not restored'}
    Add-Type -AssemblyName System.Drawing
    foreach ($file in Get-ChildItem "$out/*.bmp"){
        $bmp=[Drawing.Bitmap]::new($file.FullName)
        try {$bmp.Save("$out/$($file.BaseName).png",[Drawing.Imaging.ImageFormat]::Png)}
        finally {$bmp.Dispose()}
    }
    "Verified gameplay: $out"
} finally {
    Pop-Location
    $env:WANG_EXE=$prior
}
