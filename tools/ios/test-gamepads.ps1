#requires -Version 7.5
# Check the exact two game exports, without touching dist or a device.
param([string]$Demo2D,[string]$Demo3D,[switch]$RequireSwift,[switch]$Custom)
$ErrorActionPreference='Stop'
$root=(Get-Item "$PSScriptRoot/../..").FullName
$out=[IO.Directory]::CreateDirectory("$root/build/ios-gamepads/$([guid]::NewGuid().ToString('N'))").FullName
"Evidence: $out"
if ([bool]$Demo2D -ne [bool]$Demo3D) {throw 'Provide both iOS exports or neither'}
$checks=@()
$expected=if ($Custom) { '1,2,4,8,64,64,16,32,16,32,16,32,48,64,1,2,4,8' } else { '1,2,4,8,64,0,16,32,16,32,0,0,0,0,0,0,0,0' }
foreach ($demo in 'demo2d','demo3d') {
    $path=if ($demo -eq 'demo2d') {$Demo2D} else {$Demo3D}
    if (!$path) {
        & "$root/tools/templates.ps1" -Action Create -Id $demo -ScenePreset gameplay -Project "$out/$demo"
        if ($LASTEXITCODE) {throw 'Cannot create gameplay project'}
        if ($Custom) { Copy-Item -LiteralPath "$root/examples/gamepad/gamepad.settings.json" -Destination "$out/$demo" }
        & "$root/tools/player.ps1" ios -Project "$out/$demo" -OutDir "$out/$demo-export"
        $path="$out/$demo-export/BlackEngine-iOS.zip"
    }
    $path=(Get-Item -LiteralPath $path).FullName
    $zip=[IO.Compression.ZipFile]::OpenRead($path)
    try {
        foreach ($item in 'Player/AppleGamepad.swift','Player/PadState.swift','Player/Player.swift','GamepadProbe.swift','GameController.plist','archive.ps1') {
            $entry=$zip.GetEntry($item)
            if (!$entry -or @($zip.Entries | Where-Object FullName -EQ $item).Count -ne 1) {throw "Missing or duplicate: $item"}
            $stream=$entry.Open()
            try {$hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream))}
            finally {$stream.Dispose()}
            if ($hash -cne (Get-FileHash -LiteralPath "$PSScriptRoot/$(Split-Path -Leaf $item)").Hash) {throw "Stale gamepad source: $item"}
        }
        if ($zip.GetEntry('Player/GamepadProbe.swift')) {throw 'Probe cannot be in app target'}
        $reader=[IO.StreamReader]::new($zip.GetEntry('Player/SceneBuild.swift').Open())
        try { $lines=$reader.ReadToEnd() -split '\r?\n' } finally { $reader.Dispose() }
        if ($lines -cnotcontains "let beGamepadMap: [Int32] = [$expected]") { throw 'Unexpected gamepad bindings' }
        foreach ($name in 'project.yml','Player/blackengine.cpp') {
            $reader=[IO.StreamReader]::new($zip.GetEntry($name).Open())
            try {$text=$reader.ReadToEnd()} finally {$reader.Dispose()}
            if ($name -eq 'project.yml') {
                if (!$text.Contains('sdk: GameController.framework') -or !$text.Contains('INFOPLIST_FILE: GameController.plist')) {
                    throw 'Missing GameController linkage or Info.plist'
                }
            } elseif (!$text.Contains('#define BE_PROJECT_GAME 1') -or
                      $text.Contains('#define BE_PROJECT_SPRITES 1') -ne ($demo -eq 'demo2d')) {throw 'Wrong game ABI'}
        }
        $checks+=[ordered]@{template=$demo;export=$path;sha256=(Get-FileHash -LiteralPath $path).Hash}
    } finally {$zip.Dispose()}
}
$swift=Get-Command swiftc -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
if ($swift) {
    $probe=if ($IsWindows) {"$out/Probe.exe"} else {"$out/Probe"}
    & $swift.Source -parse-as-library "$PSScriptRoot/PadState.swift" "$PSScriptRoot/GamepadProbe.swift" -o $probe
    if ($LASTEXITCODE) {throw 'Swift probe compilation failed'}
    & $probe
    if ($LASTEXITCODE) {throw 'Swift controller snapshot probe failed'}
} elseif ($RequireSwift) {throw 'Swift compiler required'}
else {'SKIP Swift snapshot probe: swiftc unavailable'}
[ordered]@{exports=$checks;bindings=$expected;swiftProbeRan=[bool]$swift;appleBuildVerified=$false;controllerTested=$false} |
    ConvertTo-Json -Depth 5 | Tee-Object -FilePath "$out/report.json"
