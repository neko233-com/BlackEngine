#requires -Version 7.7
param([switch]$Hardware)
$ErrorActionPreference='Stop'
$select="$PSScriptRoot/graphics.ps1"
$player="$PSScriptRoot/../player.ps1"
foreach ($name in 'auto','dx12','D3D12','d3d12') {
    $package=& $select -Backend $name
    if ($package.Id -cne 'd3d12' -or $package.Surface -cne 'DXGI' -or
        $package.Api -cne 'Direct3D' -or $package.Version -cne '12' -or $package.FeatureLevel -cne '12_0' -or
        $package.Entry -ne (Get-Item "$PSScriptRoot/build.ps1").FullName) { throw 'Unexpected D3D12 package route' }
}
foreach ($name in 'dx12','D3D12') {
    $route=& $select -Backend $name -Operation scene-readback
    if ($route.Id -cne 'd3d12' -or $route.Version -ne '12' -or $route.FeatureLevel -ne '12_0' -or
        $route.Entry -ne (Get-Item "$PSScriptRoot/../d3d12/scene.ps1").FullName) { throw 'Unexpected D3D12 route' }
}
function Reject([string]$target,[hashtable]$options,[string]$why) {
    try { & $player $target @options }
    catch {
        if (!$_.Exception.Message.Contains($why)) { throw }
        "Rejected: $($_.Exception.Message)"
        return
    }
    throw "Expected rejection: $why"
}
Reject windows @{GraphicsBackend='dx13'} 'Unregistered'
Reject windows @{GraphicsBackend='../d3d12'} 'Unregistered'
Reject windows @{GraphicsBackend='soft'} 'Unregistered'
Reject android @{GraphicsBackend='dx12'} 'Android Player requires the Vulkan graphics backend'
Reject windows @{ReadbackOnly=$true} 'explicit graphics backend'
foreach ($backend in 'wgl','WGL') {
    Reject windows @{GraphicsBackend=$backend} 'Windows Player requires D3D12'
    Reject windows @{GraphicsBackend=$backend;ReadbackOnly=$true} 'Windows Player requires D3D12'
    try { & "$PSScriptRoot/build.ps1" -GraphicsBackend $backend }
    catch {
        if (!$_.Exception.Message.Contains('Windows Player requires D3D12')) { throw }
        continue
    }
    throw 'Direct Windows build accepted WGL'
}
Reject windows @{GraphicsBackend='dx12';ReadbackOnly=$true;VerifyInstall=$true} 'cannot be combined'
Reject windows @{GraphicsBackend='dx12';ReadbackOnly=$true;Scene='unused';Project='unused'} 'just one'
Reject windows @{GraphicsBackend='dx12';ReadbackOnly=$true;Project=''} 'valid graph'
'PASS: Windows graphics strategy'
if (!$Hardware) { return }
$dir=[IO.Directory]::CreateDirectory("$PSScriptRoot/../../build/graphics-check-$([guid]::NewGuid().ToString('N'))").FullName
$project="$dir/Studio"
& "$PSScriptRoot/../templates.ps1" -Action Create -Project $project -Id demo3d -ScenePreset gameplay | Out-Null
$frames=foreach ($group in 'main','night','main') {
    $lines=& $player windows -GraphicsBackend d3d12 -ReadbackOnly -Project $project -AssetGroup $group
    $json=$lines | Where-Object { $_ -is [string] -and $_.StartsWith('{') }
    if (!$json) { throw "No readback report: $lines" }
    $frame=$json|ConvertFrom-Json
    if ($frame.backend -ne 'd3d12' -or $frame.triangles -lt 1 -or $frame.nonblack -lt 1 -or
        $frame.nonblack -eq $frame.width*$frame.height -or (Get-FileHash $frame.image).Hash -cne $frame.imageSha256) {
        throw "Unexpected $group framebuffer"
    }
    $frame
}
if ($frames.Count -ne 3) { throw 'Missing frames' }
foreach ($field in 'meshSha256','imageSha256') {
    if ($frames[0].$field -ceq $frames[1].$field -or $frames[0].$field -cne $frames[2].$field) {
        throw "Variant change or repeatability failed: $field"
    }
}
$frames|ConvertTo-Json|Set-Content "$dir/frames.json"
"PASS: D3D12 main/night/main: $dir/frames.json"
