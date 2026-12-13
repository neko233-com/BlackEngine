#requires -Version 7.5
# One untextured, silent, stationary object. Use the public scene compiler and a unique test package.
param(
    [string]$Manager = 'C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance = 0,
    [string]$Adb = 'adb.exe'
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$out = [IO.Directory]::CreateDirectory("$root/build/android-static").FullName
$package = 'com.neko233.blackengine.static' + [guid]::NewGuid().ToString('N').Substring(0,10)
$scene = "$out/stationary.scene.json"
@"
{
  "format": "be.scene/1",
  "camera": {"eye":[0,2,5],"target":[0,0,0],"fov":45},
  "sun": {"direction":[0,-1,0],"intensity":0,"ambient":1},
  "behavior": {"key":7,"initial":8,"states":[{"id":8,"speed":0}]},
  "nodes": [{"id":9,"name":"still","mesh":"cube","rgb":"00CC99","spin":true,"position":[0,0,0],"scale":[1.3,1.3,1.3]}]
}
"@ | Set-Content -LiteralPath $scene -Encoding utf8NoBOM
$label = '@花园 & "islands"  <A> 100% \n O''Neil ? ⭐'
$build = & {
    $PSDefaultParameterValues = @{
        'pack-apk.wang.ps1:Package'=$package
        'pack-apk.wang.ps1:Label'=$label
        'pack-apk.wang.ps1:VersionName'='255.255.65535'
        'pack-apk.wang.ps1:VersionCode'=9999
    }
    & "$root/tools/player.ps1" android -Scene $scene -OutDir $out
}
$build | Set-Content "$out/build.log"
if ("PACKAGE=$package" -cnotin $build) { throw 'The static test APK was not isolated' }
$test = @{ Manager=$Manager; Instance=$Instance; Adb=$Adb; Package=$package; Label=$label; VersionName='255.255.65535'; VersionCode=9999; Apk="$out/blackengine-game.apk" }
$verify = "$PSScriptRoot/verify-mumu.ps1"
& $verify @test -EvidenceDir $out -AllowStatic
. "$PSScriptRoot/tests/mumu-helpers.ps1"
try {
    if (!$report.allowStatic -or $report.visiblePixels -le 0 -or $report.readbacks.'0' -ne $report.readbacks.'24' -or
        !($report.frames -match 'Behavior initial id=8 age=0 phase=0')) { throw 'Stationary frame check failed' }
    try {
        & $verify @test -EvidenceDir "$out/dynamic"
        throw 'Default dynamic probe incorrectly accepted stationary frames'
    } catch {
        if ($_.Exception.Message -ne 'Missing changing native frames') { throw }
        'Default dynamic probe correctly rejected stationary frames'
    }
} finally {
    Device uninstall $package
}
