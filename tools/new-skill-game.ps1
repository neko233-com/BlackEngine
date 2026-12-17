#requires -Version 7.5
# Opt-in authored game. Never patch a pre-existing project.
param([Parameter(Mandatory)][string]$Project,
      [string]$FrameworkRoot="$PSScriptRoot/../../Framework233-BlackEngine",
      [string]$ApplicationId)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$Project=[IO.Path]::TrimEndingDirectorySeparator($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Project))
if ([IO.Path]::Exists($Project)) { throw 'Choose a new project directory' }
$parent=[IO.Path]::GetDirectoryName($Project)
if (![IO.Directory]::Exists($parent)) { throw 'Choose an existing project parent folder' }
$ancestor=[IO.DirectoryInfo]::new($parent)
while ($ancestor) {
    if ($ancestor.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Project parent links are not allowed' }
    $ancestor=$ancestor.Parent
}
$tool=(Get-Item -LiteralPath "$FrameworkRoot/tools/framework.ps1").FullName
$files=@{
    'skill-game.wang.in'='src/gameplay.wang'
    'skill-game.test.wang.in'='tests/skill_game.test.wang'
    'skill-game.md'='SKILLS.md'
}
foreach ($name in $files.Keys) { $null=Get-Item -LiteralPath "$PSScriptRoot/../templates/$name" }
$opts=@{}
if ($PSBoundParameters.ContainsKey('ApplicationId')) { $opts.ApplicationId=$ApplicationId }
# Stage under the same parent with the real leaf name (title and app metadata).
# Publish once, only after the vendored project passes the actual Wang checker.
$stage=Join-Path $parent ('.be-skills-'+[guid]::NewGuid().ToString('N'))
$tmp=New-Item -ItemType Directory -Path $stage
try {
    $work=Join-Path $stage ([IO.Path]::GetFileName($Project))
    $info=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $work @opts
    $null=& $tool -Project $work -Action Install
    foreach ($name in $files.Keys) {
        [IO.File]::Copy("$PSScriptRoot/../templates/$name","$work/$($files[$name])",$name -eq 'skill-game.wang.in')
    }
    [IO.File]::AppendAllText("$work/AGENTS.md","`n- See SKILLS.md and tests/skill_game.test.wang. Skill bindings and timelines are project code in src/gameplay.wang. Keep assets/main.scene in the main package. Never install project toolbar commands by default.`n")
    $null=& "$PSScriptRoot/templates.ps1" -Action Check -Project $work
    [IO.Directory]::Move($work,$Project)
    $info
} finally {
    $actual=Get-Item -LiteralPath $stage -Force
    if ($actual.FullName -ceq $tmp.FullName -and $actual.Parent.FullName -eq $parent -and
        $actual.Name -cmatch '^\.be-skills-[a-f0-9]{32}$' -and !$actual.LinkType) {
        Remove-Item -LiteralPath $actual.FullName -Recurse -Force
    }
}
