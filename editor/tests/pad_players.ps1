#requires -Version 7.5
# Four disposable project builds, no installation, no desktop input.
param(
    [Parameter(Mandatory)][string]$Engine,
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][string]$Evidence,
    [switch]$Sprites,
    [switch]$AndroidOnly
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$Engine=(Get-Item -LiteralPath $Engine).FullName
$Project=(Get-Item -LiteralPath $Project).FullName
$Evidence=(Get-Item -LiteralPath $Evidence).FullName
if (!(Test-Path -LiteralPath "$Project/.editor-disposable" -PathType Leaf)) { throw 'Expected disposable QA project' }
if ($AndroidOnly) {
    $Evidence=[IO.Directory]::CreateDirectory("$Evidence/android-input-$([guid]::NewGuid().ToString('N'))").FullName
    "Android evidence: $Evidence"
}
$dist="$Evidence/players"
$proof="$Evidence/pad-proof"
if ([IO.Path]::Exists($dist) -or [IO.Path]::Exists($proof)) { throw 'Use a fresh evidence directory' }
$kind=$Sprites ? '2d' : '3d'
if ((Get-Content "$Project/blackengine.project.json" -Raw | ConvertFrom-Json).template -cne "demo$kind") { throw 'Wrong fixture template' }
$source="$Project/gamepad.settings.json"
function Binding-Hash($File) {
    if (Test-Path -LiteralPath $File) { return (Get-FileHash -LiteralPath $File).Hash }
    return 'absent'
}
$keyboardSource="$Project/keyboard.settings.json"
$keyboard=& "$Engine/tools/keyboard-map.ps1" -Project $Project -Sprites:$Sprites
if ($keyboard.Length -ne 50) { throw 'Expected 50 keyboard slots' }
$keyboardBefore=Binding-Hash $keyboardSource
$before=Binding-Hash $source
$expected=1,2,4,8,0,64,16,32,16,32,0,18,0,0,0,0,0,0
$map=& "$Engine/tools/gamepad-map.ps1" -Project $Project
# Only the separate keyboard editor fixture may omit a custom gamepad map.
# The four-target controller gate always requires the original 18 overrides.
if ($AndroidOnly -and $before -eq 'absent' -and
    [IO.File]::ReadAllText("$Project/.editor-disposable") -ceq 'keyboard-ui') {
    if ($keyboardBefore -eq 'absent' -or $keyboard[0] -ne 0 -or $keyboard[9] -ne 1 -or $keyboard[10] -ne 18) {
        throw 'Expected keyboard editor overrides A=0 J=1 K=18'
    }
    $expected=1,2,4,8,64,0,16,32,16,32,0,0,0,0,0,0,0,0
    $map=& "$Engine/tools/gamepad-map.ps1" -Map $map
}
$csv=$expected -join ','
if (($map -join ',') -cne $csv) { throw 'Editor mapping does not match the expected 18 slots' }
$null=[IO.Directory]::CreateDirectory($proof)
if (!$AndroidOnly) {
    . "$Engine/tools/windows/read-frame.ps1"
    . "$Engine/tools/windows/renderer-probe.ps1"
}

function Check-Windows {
    $dir=[IO.Directory]::CreateDirectory("$proof/windows").FullName
    $exe="$dist/windows/BlackEnginePlayer.exe"
    $msi=@(Get-ChildItem -LiteralPath "$dist/windows" -Filter '*.msi' -File)
    if ($msi.Count -ne 1) { throw 'Expected one project MSI' }
    $wix=if ($env:WIX_EXE) { $env:WIX_EXE }
         elseif (Test-Path "$Engine/build/wix5/wix.exe") { "$Engine/build/wix5/wix.exe" }
         else { (Get-Command wix -CommandType Application).Source }
    & $wix msi decompile -x "$dir/payload" -o "$dir/installer.wxs" $msi[0].FullName *> "$dir/wix.log"
    if ($LASTEXITCODE) { throw 'MSI extraction failed' }
    $hash=(Get-FileHash -LiteralPath $exe).Hash
    $payload=@(Get-ChildItem "$dir/payload" -File -Recurse | Get-FileHash)
    if ($hash -cnotin $payload.Hash) { throw 'MSI did not contain tested executable' }

    $game=$true
    $frameWidth=960; $frameHeight=540
    $frame=[byte[]]::new($frameWidth*$frameHeight*4)
    $metrics=[Collections.Generic.List[object]]::new()
    $states=@{}
    $start=[Diagnostics.ProcessStartInfo]::new($exe,'--verify')
    $start.Environment['LOCALAPPDATA']=$dir
    $start.WorkingDirectory="$dist/windows"
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
    $proc=[Diagnostics.Process]::Start($start)
    $trace=$proc.StandardError.ReadToEndAsync()
    # Engine Y probe: slot 2 with focus + foreground, raw XInput physical
    # button mask, LX/LY, LT/RT, RX/RY. Each sample itself has zero ticks.
    function Sample([int]$Buttons=0,[byte]$LT=0,[byte]$RT=0,[int16]$RX=0,[int16]$RY=0) {
        $data=[byte[]](@(89,2,3)+[BitConverter]::GetBytes([uint16]$Buttons)+@(0,0,0,0,$LT,$RT)+
            [BitConverter]::GetBytes($RX)+[BitConverter]::GetBytes($RY))
        $proc.StandardInput.BaseStream.Write($data,0,$data.Length)
        $proc.StandardInput.BaseStream.Flush()
        $null=Read-Frame "sample-$($metrics.Count)" 0
    }
    function Step([string]$Tag,[int]$Mask,[int]$Ticks=1) {
        $ns=($Ticks -eq 8) ? 133333334 : 16666667
        $null=Read-Frame $Tag -ElapsedNs $ns -Png:($Tag -in 'south','east','rt','reset')
        $metrics[-1].expected=$Mask
        $metrics[-1].ticks=$Ticks
    }
    try {
        $null=Read-Frame open 0
        $null=Read-Frame focus 65
        $physical=4,8,1,2,0x1000,0x2000,0x4000,0x8000,0x100,0x200,0,0,0x40,0x80,0,0,0,0
        for ($i=0;$i -lt 18;$i++) {
            Sample
            switch ($i) {
                10 { Sample -LT 255 }
                11 { Sample -RT 255 }
                14 { Sample -RX -32768 }
                15 { Sample -RX 32767 }
                16 { Sample -RY 32767 }
                17 { Sample -RY -32768 }
                default { Sample $physical[$i] }
            }
            Step "slot-$i" $expected[$i]
        }
        Sample -RT 89; Step below 0
        Sample -RT 90; Step rt 18
        Sample -RT 77; Step latched ($Sprites ? 2 : 18)
        Sample -RT 63; Step release 0
        Sample 0x10; Step start 0
        Sample 0x30; Step reset 128
        Sample 0x30; Step heldReset 0
        if ($Sprites) {
            Sample
            foreach ($i in 1..3) { $null=Read-Frame "battle-$i" 85 }
        } else {
            Sample 8
            foreach ($i in 1..3) { Step "approach-$i" 2 8 }
        }
        Sample 0x1000; Step south 0
        Sample 0x2000; Step east 64
        $proc.StandardInput.Close()
        if (!$proc.WaitForExit(10000) -or $proc.ExitCode) { throw 'Windows probe failed to stop' }
        $playerLog=$trace.Result
        $playerLog | Set-Content "$dir/renderer.txt"
        if ($playerLog -notmatch 'XInput system API checked; simulated input only') { throw 'No OS XInput check' }
        $renderer=Get-PlayerRenderer $playerLog d3d12
        Get-GameTrace 0
        $tests=@($metrics | Where-Object { $_.Contains('expected') })
        $tests | ConvertTo-Json -Depth 6 | Set-Content "$dir/masks.json"
        foreach ($row in $tests) {
            if ($row.state.buttons -ne $row.expected -or $row.state.ticks -ne $row.ticks) {
                throw "$($row.tag): expected $($row.expected)/$($row.ticks), got $($row.state.buttons)/$($row.state.ticks)"
            }
        }
        if ($states.rt.x -le $states.below.x -or $states.release.x -ne $states.latched.x) { throw 'RT motion mismatch' }
        if (!$Sprites -and ($states.south.score -ne 0 -or $states.east.score -ne 1)) { throw 'East pickup mismatch' }
        if ($Sprites -and ($states.south.status -ne 1 -or $states.east.status -ne 0)) { throw 'East upgrade mismatch' }
        [ordered]@{renderer=$renderer;exe=$hash;msi=(Get-FileHash $msi[0].FullName).Hash;checks=$tests.Count;frames=$metrics.Count}
    } finally {
        if (!$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
        $proc.Dispose()
    }
}

function Read-Entry($Zip,[string]$Name) {
    $entry=@($Zip.Entries | Where-Object FullName -CEQ $Name)
    if ($entry.Count -ne 1) { throw "Missing or duplicate: $Name" }
    $reader=[IO.StreamReader]::new($entry[0].Open())
    try { $reader.ReadToEnd() } finally { $reader.Dispose() }
}
function Check-iOS {
    $file="$dist/ios/BlackEngine-iOS.zip"
    $zip=[IO.Compression.ZipFile]::OpenRead($file)
    try {
        $swift=Read-Entry $zip 'Player/SceneBuild.swift'
        if (($swift -split '\r?\n') -cnotcontains "let beGamepadMap: [Int32] = [$csv]") { throw 'Wrong Swift binding table' }
        foreach ($name in 'AppleGamepad.swift','PadState.swift','Player.swift') {
            if ((Read-Entry $zip "Player/$name") -cne (Get-Content "$Engine/tools/ios/$name" -Raw)) { throw "Stale Swift $name" }
        }
        if (!(Read-Entry $zip 'project.yml').Contains('sdk: GameController.framework')) { throw 'Missing GameController' }
        [ordered]@{zip=(Get-FileHash $file).Hash;sourceOnly=$true;masks=$map}
    } finally { $zip.Dispose() }
}

function Get-DexMethod([string[]]$Lines,[string]$Signature) {
    $headers=@(for ($i=0;$i -lt $Lines.Length;$i++) {
        if ($Lines[$i].EndsWith("] $Signature",[StringComparison]::Ordinal)) { $i }
    })
    if ($headers.Count -ne 1) { throw "Expected exactly one DEX method: $Signature" }
    $start=$headers[0]
    $end=$start+1
    while ($end -lt $Lines.Length -and $Lines[$end] -cmatch '^[0-9a-f]+:.*\|[0-9a-f]+:') { $end++ }
    if ($end -le $start+1) { throw "No DEX code for $Signature" }
    $Lines[$start..($end-1)]
}
function Read-DexMap([string[]]$Code,[byte[]]$Bytes,[string]$Field,[int[]]$Expected) {
    # Bind the payload to the register written to this field in <clinit>.
    # The two arrays may be initialized in either order.
    $target=[regex]::Escape("Lcom/blackengine/player/PlayerConfig;.$Field" + ':[I')
    $writes=@(for ($i=0;$i -lt $Code.Length;$i++) {
        if ($Code[$i] -cmatch "sput-object v\d+, $target ") { $i }
    })
    if ($writes.Count -ne 1 -or $writes[0] -lt 4) { throw "Missing or duplicate initializer: $Field" }
    $i=$writes[0]
    if ($Code[$i] -cnotmatch 'sput-object (v\d+),') { throw "Unknown output register: $Field" }
    $reg=$Matches[1]
    if ($Code[$i-2] -cnotmatch "new-array $reg, (v\d+), \[I ") { throw "Not an int array: $Field" }
    $sizeReg=$Matches[1]
    if ($Code[$i-3] -cnotmatch "const(?:/16)? $sizeReg, #int $($Expected.Length) ") { throw "Wrong allocation size: $Field" }
    if ($Code[$i-1] -cnotmatch "^([0-9a-f]+):.*fill-array-data $reg, ([0-9a-f]+) // \+([0-9a-f]+)") {
        throw "Expected referenced array data: $Field"
    }
    $pos=[Convert]::ToInt32($Matches[1],16)+2*[Convert]::ToInt32($Matches[3],16)
    $address=[Convert]::ToInt32($Matches[2],16)
    $payload=@($Code | Where-Object {
        $_ -cmatch '^([0-9a-f]+):.*\|([0-9a-f]+): array-data ' -and
            [Convert]::ToInt32($Matches[1],16) -eq $pos -and [Convert]::ToInt32($Matches[2],16) -eq $address
    })
    if ($payload.Count -ne 1 -or $pos%4 -ne 0 -or $pos+8+4*$Expected.Length -gt $Bytes.Length -or
        [BitConverter]::ToUInt16($Bytes,$pos) -ne 0x0300 -or [BitConverter]::ToUInt16($Bytes,$pos+2) -ne 4 -or
        [BitConverter]::ToUInt32($Bytes,$pos+4) -ne $Expected.Length) {
        throw "Invalid DEX int array payload: $Field"
    }
    [int[]]$values=@(for ($slot=0;$slot -lt $Expected.Length;$slot++) { [BitConverter]::ToInt32($Bytes,$pos+8+4*$slot) })
    if (($values -join ',') -cne ($Expected -join ',')) { throw "APK $Field bindings differ" }
    [ordered]@{offset=$pos;values=$values}
}
function Check-Android {
    $file="$dist/android/blackengine-game.apk"
    $dex="$proof/classes.dex"
    $zip=[IO.Compression.ZipFile]::OpenRead($file)
    try {
        $entry=@($zip.Entries | Where-Object FullName -CEQ 'classes.dex')
        if ($entry.Count -ne 1) { throw 'Expected a unique classes.dex' }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry[0],$dex)
    } finally { $zip.Dispose() }
    $embedded=Get-ChildItem "$env:ProgramFiles/Unity/Hub/Editor/*/Editor/Data/PlaybackEngines/AndroidPlayer" -Directory -ErrorAction Ignore |
        Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
    $sdk=if ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT }
         elseif (Test-Path "$env:LOCALAPPDATA/Android/Sdk/build-tools") { "$env:LOCALAPPDATA/Android/Sdk" }
         else { "$embedded/SDK" }
    $tool=Get-ChildItem "$sdk/build-tools/*/dexdump.exe" | Sort-Object FullName -Descending | Select-Object -First 1
    $lines=& $tool.FullName -d $dex
    if ($LASTEXITCODE) { throw 'APK dexdump failed' }
    $init=@(Get-DexMethod $lines 'com.blackengine.player.PlayerConfig.<clinit>:()V')
    $consumer=@(Get-DexMethod $lines 'com.blackengine.player.PlayerGame.<init>:()V')
    ($init+$consumer) | Set-Content "$proof/dex-map.txt"
    $bytes=[IO.File]::ReadAllBytes($dex)
    $padData=Read-DexMap $init $bytes GAMEPAD_MAP $expected
    $keyData=Read-DexMap $init $bytes KEYBOARD_MAP $keyboard
    # Verify the actual PlayerGame constructor passes both arrays in order.
    $calls=@(for ($i=0;$i -lt $consumer.Count;$i++) {
        if ($consumer[$i].Contains('Lcom/blackengine/player/PlayerInput;.<init>:')) { $i }
    })
    if ($calls.Count -ne 1 -or $calls[0] -lt 5) { throw 'Expected one PlayerInput constructor call' }
    $i=$calls[0]
    if ($consumer[$i] -cnotmatch 'invoke-direct \{(v\d+), (v\d+), (v\d+), (v\d+)\}, Lcom/blackengine/player/PlayerInput;\.<init>:\(Z\[I\[I\)V ') {
        throw 'Expected PlayerInput(boolean,int[],int[])'
    }
    # D8 can materialize the inlined SPRITES constant after the two loads.
    # Match all four distinct argument registers, not instruction positions.
    $receiver=$Matches[1]; $modeReg=$Matches[2]; $padReg=$Matches[3]; $keyReg=$Matches[4]
    $setup=$consumer[($i-4)..($i-1)] -join [Environment]::NewLine
    $spriteFlag=$Sprites ? 1 : 0
    if (@($receiver,$modeReg,$padReg,$keyReg | Sort-Object -Unique).Count -ne 4 -or
        !$setup.Contains("new-instance $receiver, Lcom/blackengine/player/PlayerInput; ") -or
        !$setup.Contains("const/4 $modeReg, #int $spriteFlag ") -or
        !$setup.Contains("sget-object $padReg, Lcom/blackengine/player/PlayerConfig;.GAMEPAD_MAP:[I ") -or
        !$setup.Contains("sget-object $keyReg, Lcom/blackengine/player/PlayerConfig;.KEYBOARD_MAP:[I ")) {
        throw 'Both APK maps must be passed to PlayerInput, gamepad then keyboard'
    }
    # Run the actual Java sampler on the host JVM with these DEX values.
    # This is neither an APK installation nor Android hardware input.
    $jdk=if ($embedded) { "$embedded/OpenJDK" } else { $env:JAVA_HOME }
    @'
package com.blackengine.player;
import static com.blackengine.player.PlayerInput.*;
public final class PadProbe {
    static int checks;
    static void check(PlayerInput p, int first, int held) {
        int batch=p.consume();
        if(batch!=(first | held<<8)) throw new AssertionError("Bad Android mask: "+batch);
        checks++;
    }
    public static void main(String[] args) {
        boolean sprites=args[0].equals("2d");
        int[] map=new int[18];
        for(int i=0;i<18;i++) map[i]=Integer.parseInt(args[i+1]);
        int[] keyboard=new int[50];
        for(int i=0;i<50;i++) keyboard[i]=Integer.parseInt(args[i+19]);
        PlayerInput p=new PlayerInput(sprites,map,keyboard);
        int continuous=sprites?15:127;
        p.key(1,SOUTH,true); check(p,map[4],map[4]&continuous);
        p.key(1,SOUTH,false);
        p.key(1,EAST,true); check(p,map[5],map[5]&continuous);
        p.key(1,EAST,false);
        p.axes(1,0,0,0,0,0,0,0,.35f); check(p,map[11],map[11]&continuous);
        p.axes(1,0,0,0,0,0,0,0,.30f); check(p,map[11]&continuous,map[11]&continuous);
        p.axes(1,0,0,0,0,0,0,0,.25f); check(p,0,0);
        p.key(1,START,true); p.key(2,SELECT,true); check(p,0,0);
        p.key(1,SELECT,true); check(p,128,0); check(p,0,0);
        p.clear();
        for(int slot=0;slot<=50;slot++) {
            int mask=slot==50?128:keyboard[slot], held=mask&continuous;
            p.keyboard(1,slot,true);  check(p,mask,held);
            p.keyboard(1,slot,true);  check(p,held,held);
            p.keyboard(1,slot,false); check(p,0,0);
            p.keyboard(1,slot,true);
            p.keyboard(1,slot,false); check(p,mask,0);
            check(p,0,0);
        }
        System.out.println(checks);
    }
}
'@ | Set-Content "$proof/PadProbe.java" -Encoding utf8NoBOM
    & "$jdk/bin/javac.exe" --release 8 -encoding UTF-8 -d $proof "$Engine/tools/android/PlayerInput.java" "$proof/PadProbe.java"
    if ($LASTEXITCODE) { throw 'Android input probe compilation failed' }
    $slots=$padData['values']+$keyData['values']
    $count=& "$jdk/bin/java.exe" -cp $proof com.blackengine.player.PadProbe $kind @slots
    if ($LASTEXITCODE -or $count -cne '263') { throw 'Android PlayerInput mask mismatch' }
    [ordered]@{apk=(Get-FileHash $file).Hash;dexOffset=$padData.offset;masks=$padData['values']
        keyboardDexOffset=$keyData.offset;keyboardMasks=$keyData['values'];hostJvmChecks=[int]$count}
}

$checks=[ordered]@{kind=$kind;simulated=$true;settings=$before;masks=$map;keyboardSettings=$keyboardBefore}
function Confirm-Bindings {
    if ((Binding-Hash $source) -cne $before -or (Binding-Hash $keyboardSource) -cne $keyboardBefore) {
        throw 'Bindings changed during player checks'
    }
}
if ($AndroidOnly) {
    & pwsh -NoProfile -File "$Engine/tools/player.ps1" android -Project $Project -OutDir "$dist/android" *> "$Evidence/android.log"
    if ($LASTEXITCODE) { throw "Android build failed: $Evidence/android.log" }
    $checks.android=Check-Android
    Confirm-Bindings
    $checks | ConvertTo-Json -Depth 10 | Set-Content "$Evidence/android-input.json"
    "PASS $kind Android: DEX 18 gamepad + 50 keyboard, JVM $($checks.android.hostJvmChecks) checks, not installed"
    return
}
$report=& "$PSScriptRoot/authored-players.ps1" -Engine $Engine -Project $Project -Evidence $Evidence
$report | ConvertTo-Json -Depth 5 | Set-Content "$Evidence/players.json"
$checks.android=Check-Android
$checks.ios=Check-iOS
$checks.windows=Check-Windows
& node "$PSScriptRoot/pad_web.mjs" $Engine $Evidence $kind
if ($LASTEXITCODE) { throw 'Hardware WebGPU input checks failed' }
$checks.web=Get-Content "$Evidence/pad-web.json" -Raw | ConvertFrom-Json
Confirm-Bindings
$checks | ConvertTo-Json -Depth 10 | Set-Content "$Evidence/pad-players.json"
$report
