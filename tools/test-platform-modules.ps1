#requires -Version 7.5
param()
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot -Parent
$tool="$root/tools/platform-modules.ps1"
$base="$root/build/platform-modules-tests-$([guid]::NewGuid().ToString('N'))"
$null=[IO.Directory]::CreateDirectory($base)
function New-Project([string]$Name,[hashtable]$Manifest,[string]$SkillText='') {
    $dir=Join-Path $base $Name
    $null=[IO.Directory]::CreateDirectory($dir)
    $Manifest | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath "$dir/blackengine.project.json" -Encoding utf8NoBOM
    if ($SkillText) {
        $null=[IO.Directory]::CreateDirectory("$dir/platform-skills/web")
        Set-Content -LiteralPath "$dir/platform-skills/web/SKILL.md" -Value $SkillText -Encoding utf8NoBOM
    }
    return $dir
}
function Refuse([scriptblock]$Run,[string]$Pattern) {
    try { $null=& $Run } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw "Unexpected error: $($_.Exception.Message)" }
        return
    }
    throw "Expected refusal matching: $Pattern"
}
$passed=0
try {
    # Every built-in platform has a skill and the hybrid contract.
    foreach ($platform in 'wechat','douyin','ios','android','windows','web','linux','macos') {
        $p=New-Project "resolve-$platform" @{format='blackengine.project/1';name='t';platformModules=@{}}
        $r=& $tool -Action Resolve -Project $p -Platform $platform | ConvertFrom-Json
        if (!$r.activated -or $r.runtime -cne 'hybrid-aot+wanglib' -or !(Test-Path -LiteralPath $r.skill.Path -PathType Leaf)) { throw "Missing builtin skill: $platform" }
        $passed++
    }
    # Activation runs project hook lifecycle in order and stages skill + JSON.
    $proj=New-Project 'hook' @{format='blackengine.project/1';name='t';platformModules=@{wechat=$true}}
    $hookDir="$proj/platform-hooks"
    $null=[IO.Directory]::CreateDirectory($hookDir)
    @'
param([string]$Event,[string]$Module,[string]$Platform,[string]$Skill)
Add-Content -LiteralPath (Join-Path $PSScriptRoot '..\hook.log') -Value "$Event|$Module|$Platform|$([IO.Path]::GetFileName($Skill))"
'@ | Set-Content -LiteralPath "$hookDir/wechat-minigame.ps1" -Encoding utf8NoBOM
$out="$proj/staged"
$r=& $tool -Action Activate -Project $proj -Platform wechat -OutDir $out -Materialize | ConvertFrom-Json
if (!$r.activated -or ($r.lifecycle -join ',') -cne 'register:wechat-minigame,resolveSkill:wechat-minigame,load:wechat-minigame,activate:wechat-minigame,ready:wechat-minigame') { throw 'Lifecycle order mismatch' }
if (!(Test-Path -LiteralPath "$out/platform-skills/wechat-minigame/SKILL.md" -PathType Leaf) -or !(Test-Path -LiteralPath "$out/platform-modules.json" -PathType Leaf)) { throw 'Export staging missing' }
if (!(Test-Path -LiteralPath "$proj/.opencode/skills/wechat-minigame/SKILL.md" -PathType Leaf)) { throw 'Materialized skill missing' }
$log=Get-Content -LiteralPath "$proj/hook.log"
if ($log.Count -ne 4 -or $log[0] -cne 'register|wechat-minigame|wechat|SKILL.md' -or $log[3] -notmatch '^ready\|') { throw 'Hook lifecycle mismatch' }
$passed++
    # Project override wins over built-in; manifest override also works.
    $proj=New-Project 'override' @{format='blackengine.project/1';name='t';platformModules=@{web=$true}} 'project-web-skill'
    $r=& $tool -Action Activate -Project $proj -Platform web | ConvertFrom-Json
    if ($r.skill.source -cne 'project' -or !$r.skill.override -or (Get-Content -LiteralPath $r.skill.path -Raw).Trim() -cne 'project-web-skill') { throw 'Project override not used' }
    Set-Content -LiteralPath "$proj/custom.md" -Value 'manifest-override' -Encoding utf8NoBOM
    $proj2=New-Project 'override2' @{format='blackengine.project/1';name='t';platformSkillOverrides=@{ios='custom.md'}}
    Set-Content -LiteralPath "$proj2/custom.md" -Value 'manifest-override' -Encoding utf8NoBOM
    $r=& $tool -Action Activate -Project $proj2 -Platform ios | ConvertFrom-Json
    if ($r.skill.source -cne 'manifest' -or (Get-Content -LiteralPath $r.skill.path -Raw).Trim() -cne 'manifest-override') { throw 'Manifest override not used' }
    $passed++
    # Disabled module refuses activation; unknown platform and traversal refused.
    $proj=New-Project 'disabled' @{format='blackengine.project/1';name='t';platformModules=@{android=$false}}
    $r=& $tool -Action Activate -Project $proj -Platform android | ConvertFrom-Json
    if ($r.activated -or $r.reason -cne 'disabled') { throw 'Disabled module activated' }
    Refuse { & $tool -Action Activate -Project $proj -Platform unknown } 'No built-in platform module'
    $proj=New-Project 'escape' @{format='blackengine.project/1';name='t';platformSkillOverrides=@{ios='../outside.md'}}
    Refuse { & $tool -Action Activate -Project $proj -Platform ios } 'project-relative|escapes project'
    $passed++
    # A throwing hook aborts activation and reports failure.
    $proj=New-Project 'hookfail' @{format='blackengine.project/1';name='t'}
    $null=[IO.Directory]::CreateDirectory("$proj/platform-hooks")
    'param([string]$Event,[string]$Module,[string]$Platform,[string]$Skill) if ($Event -eq "activate") { throw "blocked by user hook" }' | Set-Content -LiteralPath "$proj/platform-hooks/ios.ps1" -Encoding utf8NoBOM
    Refuse { & $tool -Action Activate -Project $proj -Platform ios } 'blocked by user hook'
    $passed++
    Write-Host "platform-modules tests passed: $passed"
} finally {
    if (Test-Path -LiteralPath $base) { Remove-Item -LiteralPath $base -Recurse -Force }
}