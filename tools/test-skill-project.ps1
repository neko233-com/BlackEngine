#requires -Version 7.5
# Check a real new project (including replay fixtures) and failure atomicity.
$ErrorActionPreference='Stop'
$run=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/skill-test/$([guid]::NewGuid().ToString('N'))").FullName
$project="$run/技能 训练场"
$new="$PSScriptRoot/new-skill-game.ps1"
$meta=& $new -Project $project -ApplicationId 'org.example.skill.arena' | ConvertFrom-Json
$plan=& "$PSScriptRoot/project-graph.ps1" -Project $project
$id=(& "$PSScriptRoot/player-identity.ps1" -Project $project -RequireGraph).applicationId
if ($id -cne 'org.example.skill.arena' -or $meta.scene -cne 'assets/main.scene' -or
    $meta.name -cne '技能 训练场' -or $plan.Selected.scene -cne $plan.MainScene -or
    (Test-Path -LiteralPath "$project/Editor/toolbar.beui") -or !(Test-Path -LiteralPath "$project/SKILLS.md")) {
    throw 'Unexpected skill project metadata, startup scene or extension'
}
$hash=(Get-FileHash -LiteralPath "$project/src/gameplay.wang").Hash
try {
    & $new -Project $project
    throw 'Overwrote an existing project'
} catch {
    if ($_.Exception.Message -ne 'Choose a new project directory') { throw }
}
if ((Get-FileHash -LiteralPath "$project/src/gameplay.wang").Hash -ne $hash) { throw 'Existing gameplay changed' }
# Missing dependency after extraction must fail the checker before publication.
[void][IO.Directory]::CreateDirectory("$run/incomplete/tools")
[IO.File]::WriteAllText("$run/incomplete/tools/framework.ps1",'param($Project,$Action)')
try {
    & $new -Project "$run/not-published" -FrameworkRoot "$run/incomplete" 2> "$run/rejected.log"
    throw 'Published an incomplete project'
} catch {
    if ($_.Exception.Message -notmatch 'Wang check failed') { throw }
}
if ((Test-Path -LiteralPath "$run/not-published") -or (Get-ChildItem -LiteralPath $run -Force -Filter '.be-skills-*')) {
    throw 'Partial project left behind'
}
& "$PSScriptRoot/templates.ps1" -Action Test -Project $project
"PASS: independent project, main scene, no toolbar, safe failure, replay and tests: $run"
