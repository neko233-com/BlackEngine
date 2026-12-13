#requires -Version 7.5
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$loader="$PSScriptRoot/keyboard-map.ps1"
$out=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/keymap-$([guid]::NewGuid().ToString('N'))").FullName
"Keyboard map evidence: $out"
$count=0
function Check([bool]$ok,[string]$what) {
    if (!$ok) { throw $what }
    $script:count++
}
function Reject([scriptblock]$step,[string]$why) {
    try { & $step | Out-Null } catch {
        if (!$_.Exception.Message.Contains($why)) { throw }
        $script:count++
        return
    }
    throw "Expected rejection: $why"
}
$path="$out/keyboard.settings.json"
$names=& $loader -Names
Check ($names.Length -eq 50 -and $names[17] -ceq 'KeyS' -and $names[24] -ceq 'KeyZ' -and $names[35] -ceq 'Numpad0') 'order'
$head='{"format":"be.keyboard/1"'
foreach ($sprites in $true,$false) {
    $expected=[int[]]::new(50)
    $expected[0]=1;$expected[3]=2;$expected[21]=4;$expected[17]=8
    $expected[45]=1;$expected[46]=2;$expected[47]=4;$expected[48]=8
    if ($sprites) {
        $expected[26]=16;$expected[27]=32;$expected[28]=64
        $expected[36]=16;$expected[37]=32;$expected[38]=64
    } else { $expected[16]=16;$expected[4]=32;$expected[49]=64 }
    $defaults=& $loader -Project $out -Sprites:$sprites
    Check ($defaults -is [int[]] -and ($expected -join ',') -ceq ($defaults -join ',')) 'missing file'
    $dest=[IO.Directory]::CreateDirectory("$out/template-$sprites").FullName
    for ($i=0;$i -lt $names.Length;$i++) {
        $m=$defaults.Clone()
        $m[$i]=127
        [IO.File]::WriteAllText("$dest/keyboard.settings.json",$head+',"'+$names[$i]+'":127}')
        $got=& $loader -Project $dest -Sprites:$sprites
        Check (($got -join ',') -ceq ($m -join ',')) $names[$i]
    }
}
foreach ($n in 0,49,51) { Reject { & $loader -Map ([int[]]::new($n)) } '50 keyboard' }
foreach ($bad in -1,128) {
    $m=$defaults.Clone();$m[49]=$bad
    Reject { & $loader -Map $m } '0..127'
}
[IO.File]::WriteAllText($path,($head+',"KeyA":0,"KeyK":18}').PadRight(4093),[Text.UTF8Encoding]::new($true))
$m=& $loader -Project $out
Check ($m[0] -eq 0 -and $m[10] -eq 18) '4096-byte BOM'
[IO.File]::AppendAllText($path,' ')
Reject { & $loader -Project $out } '4096'
foreach ($bad in '[]','{}','null','{"format":"be.keyboard/2"}',($head+',"KeyR":1}'),($head+',"keyX":1}'),
    ($head+',"KeyK":1,"\u004beyK":2}'),($head+',"format":"be.keyboard/1"}'),($head+',"Space\u0000":1}')) {
    [IO.File]::WriteAllText($path,$bad)
    Reject { & $loader -Project $out } 'Invalid keyboard.settings.json'
}
foreach ($v in '-1','128','-0','01','1.0','1e1','null','false','"1"','{}','[1]') {
    [IO.File]::WriteAllText($path,$head+',"KeyA":'+$v+'}')
    Reject { & $loader -Project $out } 'Invalid keyboard.settings.json'
}
[IO.File]::WriteAllBytes($path,[byte[]](0xff,0xfe,0x7b,0))
Reject { & $loader -Project $out } 'Invalid keyboard.settings.json'
[IO.File]::WriteAllText($path,$head+'}')
$dir=[IO.Directory]::CreateDirectory("$out/links").FullName
New-Item -ItemType HardLink -Path "$dir/keyboard.settings.json" -Target $path | Out-Null
Reject { & $loader -Project $dir } 'regular keyboard.settings.json'
$a="$out/base";$b="$out/variant"
& "$PSScriptRoot/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $a | Out-Null
Copy-Item -LiteralPath $a -Destination $b -Recurse
[IO.File]::AppendAllText("$b/src/gameplay.wang","`n// comparison revision`n")
[IO.File]::WriteAllText("$b/keyboard.settings.json",$head+',"KeyK":18}')
Reject { & "$PSScriptRoot/player.ps1" android -Project $a -PreviewOnly -CompareProject $b } 'matching keyboard bindings'
[IO.File]::WriteAllText("$b/keyboard.settings.json",$head+',"KeyR":0}')
foreach ($target in 'windows','android','web','ios') {
    Reject { & "$PSScriptRoot/player.ps1" $target -Project $b -OutDir "$out/$target" } 'Invalid keyboard.settings.json'
    Check (!(Test-Path -LiteralPath "$out/$target")) "no partial $target build"
}
"PASS $count keyboard mapping checks"
