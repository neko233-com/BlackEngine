#requires -Version 7.7
param([Parameter(Mandatory)][string]$Project,[Parameter(Mandatory)][string[]]$Models)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$engine=Split-Path (Split-Path $PSScriptRoot)
. "$engine/tools/wang.ps1"
. "$engine/tools/bootstrap/runtime.ps1"
$game=(Get-Item -LiteralPath $Project -Force).FullName
if(!$Models.Count -or $Models.Count -gt 16 -or @($Models|Sort-Object -Unique).Count -ne $Models.Count){throw 'Select 1..16 distinct model3 files'}
$source="$game/src/be/live2d/Scene.wang"
$manifest="$game/live2d.scene.json"
$inputs=[ordered]@{'Scene.wang'="$PSScriptRoot/Scene.wang.in";'Component.wang'="$engine/src/core/Component.wang";'GameObject.wang'="$engine/src/core/GameObject.wang"}
# Keep the projected GameObject world's WBC type distinct from WorldRender.World.
function Read-SceneSource([string]$Name){
    $body=[IO.File]::ReadAllText($inputs[$Name])
    if($Name -ceq 'GameObject.wang'){$body=$body -creplace '\bWorld\b','Live2DObjectWorld'}
    return $body
}
foreach($key in $inputs.Keys){
    $target=Join-Path (Split-Path $source) $key
    Assert-BeRuntimePath $target
    if([IO.File]::Exists($target) -and [IO.File]::ReadAllText($target) -cne (Read-SceneSource $key)){throw "Preserved existing source $target"}
}
Assert-BeRuntimePath $manifest
if([IO.File]::Exists($manifest)){
    $old=Get-Content $manifest -Raw|ConvertFrom-Json -AsHashtable
    if($old.format -cne 'be.live2d-scene/1'){throw 'Expected a managed Live2D selection'}
}
for($i=1;$i -lt $Models.Count;$i++){$null=& "$engine/tools/live2d-asset.ps1" -Project $game -Asset $Models[$i]}
$null=& "$engine/tools/live2d-package.ps1" -Action enable -Project $game -Model $Models[0]
$null=[IO.Directory]::CreateDirectory((Split-Path $source))
foreach($key in $inputs.Keys){
    $target=Join-Path (Split-Path $source) $key
    if(![IO.File]::Exists($target)){
        $stream=[IO.File]::Open($target,'CreateNew','Write','None')
        try{$stream.Write([Text.Encoding]::UTF8.GetBytes((Read-SceneSource $key)))}finally{$stream.Dispose()}
    }
}
$json=[ordered]@{format='be.live2d-scene/1';models=$Models}|ConvertTo-Json
if(![IO.File]::Exists($manifest) -or [IO.File]::ReadAllText($manifest) -cne $json){
    $tmp="$manifest.$([guid]::NewGuid().ToString('N')).tmp"
    try{[IO.File]::WriteAllText($tmp,$json);[IO.File]::Move($tmp,$manifest,$true)}finally{[IO.File]::Delete($tmp)}
}
$json
