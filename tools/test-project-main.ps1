#requires -Version 7.5
# -Packages is the directory containing the two complete build trees for the same 3D template.
param([string]$Packages)
$ErrorActionPreference='Stop'
$cli="$PSScriptRoot/templates.ps1"
$resolve="$PSScriptRoot/project-graph.ps1"
$work=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/main-check-$([guid]::NewGuid().ToString('N'))").FullName
function Expect-Rejection($Reason) {
    try { $null=& $resolve -Project $project -AssetGroup night }
    catch { if ($_.Exception.Message -notmatch $Reason) { throw }; "rejected: $Reason"; return }
    throw "Accepted invalid scene: $Reason"
}
foreach ($id in 'demo2d','demo3d') {
    foreach ($preset in 'behavior','models','gameplay') {
        $project="$work/$id-$preset"
        $meta=& $cli -Action Create -Project $project -Id $id -ScenePreset $preset | ConvertFrom-Json
        $plan=& $resolve -Project $project
        if ($meta.scene -cne 'assets/main.scene' -or $plan.Selected.scene -cne $plan.MainScene -or
            (Test-Path "$project/assets/game.scene.json") -or (Test-Path "$project/Editor/toolbar.beui") -or
            (Test-Path "$project/Editor/Extensions.wang") -or (Test-Path "$project/Editor/ExtraUnityPlayBar.wang")) {
            throw "Unexpected default scene or project toolbar: $id/$preset"
        }
        "OK $id/$preset"
    }
}
# Check a real cross-platform output, not the graph or build log alone.
if ($Packages) {
    foreach ($group in 'main','night') {
        $plan=& $resolve -Project $project -AssetGroup $group
        $check=@{Dist="$Packages/$group";Project=$project;AppBundle=$true}
        & "$PSScriptRoot/verify-player-texture.ps1" -Scene $plan.Selected.scene -Tint $plan.Selected.rgb @check
        if ($group -eq 'night') {
            & "$PSScriptRoot/verify-player-texture.ps1" -Scene $plan.MainScene -Tint $plan.MainTint -AdditionalMain @check
        } elseif (Test-Path "$Packages/main/web/main.bemesh") { throw 'Redundant default web mesh' }
    }
}
$graph="$project/assets/game.graph.json"
$manifest="$project/blackengine.project.json"
$original=[IO.File]::ReadAllText($graph)
$raw=[IO.File]::ReadAllText($manifest)
[IO.File]::WriteAllText($graph,$original.Replace('"main": ["common","arena"]','"main": ["common","alternate"]'))
Expect-Rejection 'must bind'
[IO.File]::WriteAllText($graph,$original.Replace('"default": "main"','"default": "night"'))
Expect-Rejection 'default to main'
[IO.File]::WriteAllText($graph,$original)
[IO.File]::WriteAllText($manifest,$raw.Replace('assets/main.scene','assets/../assets/main.scene'))
Expect-Rejection 'Invalid project startup'
[IO.File]::WriteAllText($manifest,$raw.Insert(1,'"scene":"assets/main.scene",'))
Expect-Rejection 'Duplicate manifest'
$legacy=$raw | ConvertFrom-Json -AsHashtable
$legacy.Remove('scene')
[IO.File]::WriteAllText($manifest,($legacy | ConvertTo-Json))
Expect-Rejection 'Missing project startup'
[IO.File]::Move("$project/assets/main.scene","$project/assets/game.scene.json")
[IO.File]::WriteAllText($graph,$original.Replace('main.scene','game.scene.json'))
$plan=& $resolve -Project $project
if ([IO.Path]::GetFileName($plan.MainScene) -cne 'game.scene.json') { throw 'Legacy scene lost' }
[IO.File]::WriteAllText($manifest,$raw)
Expect-Rejection 'must bind'
"PASS: templates, entry binding and legacy scene. $work"
