#requires -Version 7.7
[CmdletBinding()]
param(
    [ValidateSet('List','Show','Build')][string]$Action='List',
    [Parameter(Mandatory)][string]$Project,
    [string]$Name,
    [string]$OutDir
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/scripts/guard.ps1"
. "$PSScriptRoot/player-boundary.ps1"
if (($Action -eq 'List' -and $Name) -or ($Action -ne 'List' -and !$Name)) {
    throw 'Show and Build require -Name. List reads the whole file.'
}
if ($OutDir -and $Action -ne 'Build') { throw 'OutDir requires a Build action' }
$folder=Get-Item -LiteralPath $Project -Force
if (!$folder.PSIsContainer -or $folder.LinkType -or
    !(Test-Path -LiteralPath (Join-Path $folder.FullName 'blackengine.project.json') -PathType Leaf)) {
    throw 'Expected a regular BlackEngine project'
}
$profiles=Get-Item -LiteralPath (Join-Path $folder.FullName 'build.profiles.json') -Force
if ($profiles.PSIsContainer -or $profiles.LinkType -or
    ($profiles.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $profiles.Length -gt 64KB) {
    throw 'Expected a regular build.profiles.json of at most 64 KiB'
}
Assert-BePlayerInput $profiles.FullName
$run=New-BeRunCache
try {
    $compile=@{Wang=(Get-Wang);Root=$root;Entry=(Join-Path $root 'src/tools/BuildProfiles.wang')
        OutDir=(Join-Path $run.FullName 'bin');TimeoutSeconds=90;ExtraArgs=@('--backend','native','--no-plugins')}
    $tool=Invoke-BeBuildBin @compile
    $argsForProfile=@()
    if ($Name) { $argsForProfile=@($Name) }
    Push-Location -LiteralPath $folder.FullName
    try { $result=Invoke-BeProcess $tool.Exe.FullName $argsForProfile 30 }
    finally { Pop-Location }
    if ($Action -ne 'Build') { return $result }

    $profile=$result | ConvertFrom-Json -AsHashtable
    if ($profile.target -eq 'android' -and $profile.renderer -eq 'vulkan') {
        throw '[blocked] The production Android Vulkan Player is awaiting the Wang native renderer. Select GLES or auto for this build.'
    }
    if (!$OutDir) {
        $identity=& "$PSScriptRoot/player-identity.ps1" -Project $folder.FullName
        $OutDir=Join-Path $root "dist/projects/$($identity.applicationId)/$($profile.target)/profiles/$($profile.id)"
    }
    $player=@{Target=$profile.target;Project=$folder.FullName;OutDir=$OutDir
        Width=$profile.width;Height=$profile.height;StripLevel=$profile.strip}
    if ($profile.assetGroup) { $player.AssetGroup=$profile.assetGroup }
    if ($profile.appBundle) { $player.AppBundle=$true }
    if ($profile.renderer -ne 'auto') {
        if ($profile.target -eq 'windows') { $player.GraphicsBackend=$profile.renderer }
    }
    & "$PSScriptRoot/player.ps1" @player
} finally {
    Close-BeRunCache $run
}
