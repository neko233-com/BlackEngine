#requires -Version 7.7
# Local BEH1 player contract. Never executed on project discovery.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Build','Pack','Check','Apply')][string]$Action,
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][ValidateSet('macos','ios','android')][string]$Target,
    [string]$Patch,
    [string]$Device,
    [switch]$Trusted
)
$ErrorActionPreference='Stop'
if (!$Trusted) {throw 'This command runs project-owned build tools. Use -Trusted only for a trusted project.'}
$dir=(Resolve-Path -LiteralPath $Project).Path
if (!(Test-Path -LiteralPath "$dir/blackengine.project.json" -PathType Leaf)) { throw 'BlackEngine project required' }
if ($Action -in 'Check','Apply' -and !$Patch) { throw 'Specify the signed active.beh with -Patch' }
$old=$env:BE_HYBRID_ENGINE
try {
    $env:BE_HYBRID_ENGINE=Split-Path $PSScriptRoot
    switch ($Action) {
        'Build' { & "$dir/tools/build-player.ps1" -Target $Target -Hybrid }
        'Pack'  { & "$dir/tools/publish-bundle.ps1" -Project $dir -Target $Target -Hot }
        'Check' { & "$dir/tools/install-hot.ps1" -Target $Target -Patch $Patch -Check }
        'Apply' { & "$dir/tools/install-hot.ps1" -Target $Target -Patch $Patch -Device $Device }
    }
} finally { $env:BE_HYBRID_ENGINE=$old }
