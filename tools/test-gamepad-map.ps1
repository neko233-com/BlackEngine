#requires -Version 7.5
# Fast project-contract tests; no device, browser or installer required.
param([switch]$Projects)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=(Get-Item "$PSScriptRoot/..").FullName
$loader="$PSScriptRoot/gamepad-map.ps1"
$out=[IO.Directory]::CreateDirectory("$root/build/gamepad-map/$([guid]::NewGuid().ToString('N'))").FullName
"Evidence: $out"
$checks=0
function Check([bool]$ok,[string]$label) {
    if (!$ok) { throw "Failed: $label" }
    $script:checks++
}
function Reject([scriptblock]$code,[string]$expected) {
    try { & $code | Out-Null }
    catch {
        if (!$_.Exception.Message.Contains($expected)) { throw }
        $script:checks++
        return
    }
    throw "Expected rejection: $expected"
}
$path="$out/gamepad.settings.json"
Check ($null -eq (& $loader -Project $out)) 'optional file'
$default=& $loader -Map $null
Check ($default -is [int[]] -and ($default -join ',') -ceq '1,2,4,8,64,0,16,32,16,32,0,0,0,0,0,0,0,0') 'default ABI'
foreach ($size in 0,1,17,19) { Reject { & $loader -Map ([int[]]::new($size)) } '18 gamepad bindings' }
foreach ($bad in -1,128,255) {
    $mutant=$default.Clone()
    $mutant[17]=$bad
    Reject { & $loader -Map $mutant } '0..127'
}
$head='{"format":"be.gamepad/1"'
[IO.File]::WriteAllText($path,($head+'}').PadRight(4096))
Check (((& $loader -Project $out) -join ',') -ceq ($default -join ',')) 'maximum size'
[IO.File]::AppendAllText($path,' ')
Reject { & $loader -Project $out } '4096'
[IO.File]::WriteAllText($path,$head+',"east":127,"south":0}',[Text.UTF8Encoding]::new($true))
$m=& $loader -Project $out
Check ($m -is [int[]] -and $m[4] -eq 0 -and $m[5] -eq 127 -and $m[6] -eq 16) 'BOM, partial, combo and disable'
$keys='left right up down south east west north lb rb lt rt ls rs aimLeft aimRight aimUp aimDown'.Split(' ')
foreach ($i in 0..17) {
    $candidate=$default.Clone()
    $candidate[$i]=127
    [IO.File]::WriteAllText($path,($head+',"'+$keys[$i]+'":127}'))
    Check (((& $loader -Project $out) -join ',') -ceq ($candidate -join ',')) $keys[$i]
}
foreach ($bad in '[]','null','{}','{"format":"be.gamepad/2"}','{"format":null}','{"format":"be.gamepad/1\u0000"}',
    '{"Format":"be.gamepad/1"}',($head+',"format":"be.gamepad/1"}'),($head+',"east":1,"\u0065ast":2}'),
    ($head+',"left\u0000":1}'),($head+',"East":1}'),($head+',"reset":1}'),($head+',}'),($head+'}{}')) {
    [IO.File]::WriteAllText($path,$bad)
    Reject { & $loader -Project $out } 'Invalid gamepad.settings.json'
}
foreach ($value in '-0','-1','01','128','1000','1e0','1.0','true','null','"64"','[1]','{}','"1;return 0;"') {
    [IO.File]::WriteAllText($path,$head+',"aimDown":'+$value+'}')
    Reject { & $loader -Project $out } 'Invalid gamepad.settings.json'
}
[IO.File]::WriteAllBytes($path,[byte[]](0xff,0xfe,0x7b,0))
Reject { & $loader -Project $out } 'Invalid gamepad.settings.json'
# Reject links even though their targets contain valid settings.
[IO.File]::WriteAllText($path,$head+'}')
$linked=[IO.Directory]::CreateDirectory("$out/linked").FullName
New-Item -ItemType HardLink -Path "$linked/gamepad.settings.json" -Target $path | Out-Null
Reject { & $loader -Project $linked } 'regular gamepad.settings.json'
$folder=[IO.Directory]::CreateDirectory("$out/folder/gamepad.settings.json")
Reject { & $loader -Project $folder.Parent.FullName } 'regular gamepad.settings.json'
$case=[IO.Directory]::CreateDirectory("$out/case").FullName
[IO.File]::WriteAllText("$case/Gamepad.settings.json",$head+'}')
Reject { & $loader -Project $case } 'regular gamepad.settings.json'
if ($Projects) {
    $a="$out/base"
    $b="$out/variant"
    & "$PSScriptRoot/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $a | Out-Null
    Copy-Item -LiteralPath $a -Destination $b -Recurse
    [IO.File]::AppendAllText("$b/src/gameplay.wang",([Environment]::NewLine+'// comparison revision'+[Environment]::NewLine))
    $config="$b/gamepad.settings.json"
    [IO.File]::WriteAllText($config,$head+',"lt":16}')
    Reject { & "$PSScriptRoot/player.ps1" android -Project $a -PreviewOnly -CompareProject $b } 'matching gamepad bindings'
    [IO.File]::WriteAllText($config,$head+',"lt":128}')
    foreach ($target in 'windows','android','web','ios') {
        Reject { & "$PSScriptRoot/player.ps1" $target -Project $b -OutDir "$out/$target" } 'Invalid gamepad.settings.json'
        Check (!(Test-Path -LiteralPath "$out/$target")) "no partial $target build"
    }
}
"PASS: $checks gamepad contract checks (projects=$Projects)"
