#requires -Version 7.7
# Keep both operations on reviewed, fixed entry points.
param([Parameter(Mandatory)][string]$Backend,
      [ValidateSet('package','scene-readback')][string]$Operation='package')
$ErrorActionPreference='Stop'
if ($Backend -eq 'wgl') { throw 'Windows Player requires D3D12. WGL is unavailable.' }
if ($Backend -notin 'auto','dx12','d3d12') { throw "Unregistered Windows graphics backend: $Backend" }
if ($Operation -eq 'scene-readback') {
    if ($Backend -eq 'auto') { throw 'Diagnostic readback requires an explicit graphics backend' }
    $entry=Get-Item -LiteralPath "$PSScriptRoot/../d3d12/scene.ps1"
    $surface='offscreen'
} else {
    $entry=Get-Item -LiteralPath "$PSScriptRoot/build.ps1"
    $surface='DXGI'
}
if ($entry.PSIsContainer -or $entry.LinkType) { throw 'Invalid Windows graphics entry point' }
[pscustomobject]@{Id='d3d12';Api='Direct3D';Version='12';Surface=$surface;
    FeatureLevel='12_0';Operation=$Operation;Entry=$entry.FullName}
