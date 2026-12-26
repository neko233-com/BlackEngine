#requires -Version 7.5
# API family/version, minimum hardware capabilities, and operations are
# independent. Never derive script paths from project data or device names.
param([Parameter(Mandatory)][string]$Backend,
      [ValidateSet('package','scene-readback')][string]$Operation='package')
$ErrorActionPreference='Stop'
$registry = @{
    wgl = @{
        Api='OpenGL'; Version='3.3'; Surface='WGL'; FeatureLevel=$null
        Operations=@{package="$PSScriptRoot/build.ps1"}
    }
    d3d12 = @{
        Api='Direct3D'; Version='12'; Surface='DXGI'; FeatureLevel='12_0'
        Operations=@{package="$PSScriptRoot/build.ps1";'scene-readback'="$PSScriptRoot/../d3d12/scene.ps1"}
    }
}
$id = $Backend.ToLowerInvariant()
if ($id -eq 'dx12') { $id='d3d12' }
if ($id -eq 'auto') {
    if ($Operation -ne 'package') { throw 'Diagnostic readback requires an explicit graphics backend' }
    $id='d3d12'
}
if (!$registry.ContainsKey($id)) { throw "Unregistered Windows graphics backend: $Backend" }
$api=$registry[$id]
if (!$api.Operations.ContainsKey($Operation)) { throw "Windows backend $id does not support $Operation" }
$entry=Get-Item -LiteralPath $api.Operations[$Operation]
if ($entry.PSIsContainer -or $entry.LinkType) { throw 'Invalid Windows graphics entry point' }
$surface=if ($Operation -eq 'scene-readback') {'offscreen'} else {$api.Surface}
[pscustomobject]@{Id=$id;Api=$api.Api;Version=$api.Version;Surface=$surface;
    FeatureLevel=$api.FeatureLevel;Operation=$Operation;Entry=$entry.FullName}
