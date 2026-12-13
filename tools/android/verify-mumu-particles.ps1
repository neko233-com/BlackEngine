#requires -Version 7.5
# Private template builds; never update an existing package, send global
# input, clear logcat or read from a project's offline profile.
param(
    [string]$Manager='C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance=0,
    [string]$Adb='adb.exe',
    [switch]$Live,
    [switch]$BuildOnly
)
$ErrorActionPreference='Stop'
$root=(Get-Item "$PSScriptRoot/../..").FullName
. "$root/tools/wang.ps1"
if (!$env:WANG_EXE) { $env:WANG_EXE=(Get-Item "$root/../wang/target/release/wang.exe").FullName }
$run=[IO.Directory]::CreateDirectory("$root/build/mumu-particles/$([guid]::NewGuid().ToString('N'))").FullName
Write-Host "MuMu particle evidence: $run"
if ($Live) { . "$PSScriptRoot/tests/live-particles.ps1" }

function New-Fixture([string]$Mode) {
    $out=[IO.Directory]::CreateDirectory("$run/$Mode").FullName
    $sprites=$Mode -in 'canvas2d','upgrade2d'
    $canvas=$sprites -or $Mode -eq 'canvas3d'
    $enabled=$Mode -ne 'disabled'
    $template=$sprites ? 'demo2d' : 'demo3d'
    $project="$out/project"
    $id='com.neko233.particleprobe.p'+[guid]::NewGuid().ToString('N').Substring(0,24)
    & "$root/tools/templates.ps1" -Action Create -Id $template -ScenePreset gameplay -Project $project *> "$out/build.log"
    if ($Mode -eq 'upgrade2d') {
        # Edit only this disposable copy. The first 8-tick batch must stop
        # after a single actual gameplay tick, awaiting the upgrade choice.
        $source="$project/src/main.wang"
        $text=[IO.File]::ReadAllText($source)
        if ([regex]::Matches($text,'xp: 0,').Count -ne 1 -or !$text.Contains('xp_next: 3,')) { throw 'Unexpected XP fixture' }
        [IO.File]::WriteAllText($source,$text.Replace('xp: 0,','xp: 3,'))
    }
    [ordered]@{
        format='blackengine.particles/1';enabled=$enabled;canvas=$canvas
        seed=233;count=48;life=48;interval=24;x=0;y=1000;z=0;rgb='FFB84D'
    } | ConvertTo-Json -Compress | Set-Content -LiteralPath "$project/assets/particles.json" -Encoding utf8NoBOM
    $plan=& "$root/tools/cook-graph.ps1" -Graph "$project/assets/game.graph.json" -Cache "$out/cache"
    $stage=[IO.Directory]::CreateDirectory("$out/stage").FullName
    Copy-Item -LiteralPath "$root/wang.toml","$root/src" -Destination $stage -Recurse
    $entry="$stage/src/player_geometry.wang"
    & "$root/tools/stage-game.ps1" -Project $project -Stage $stage -Entry $entry -Speed 1
    $signer=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
    try {
        [IO.File]::WriteAllBytes("$out/public.der",$signer.ExportSubjectPublicKeyInfo())
        if ($Live) { New-ParticleFeed "$id.dev" $signer *> "$out/publish.log" }
    }
    finally { $signer.Dispose() }
    $options=@{
        Game=$true; Sprites=$sprites; Entry=$entry; Package=$id; Label="VFX probe $Mode"; OutDir=$out
        BaseScene=$plan.Assets[$plan.Slots.main.scene].Path
        BaseTexture=$plan.Assets[$plan.Slots.main.texture].Path
        DevelopmentFeed=$true; PublicKey="$out/public.der"; Bundle=$true
    }
    & "$root/tools/pack-apk.wang.ps1" @options *>> "$out/build.log"
    $apk="$out/blackengine-game-dev.apk"
    $package="$id.dev"
    $archive=[IO.Compression.ZipFile]::OpenRead($apk)
    try {
        if ($archive.Entries.FullName -match '\.(wasm|html?|m?js)$') { throw 'Unexpected web payload' }
        $reader=[IO.StreamReader]::new($archive.GetEntry('assets/player.identity.json').Open())
        try { $identity=$reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
        if ($identity.applicationId -cne $package) { throw 'APK does not match disposable test ID' }
        $reader=[IO.StreamReader]::new($archive.GetEntry('classes.dex').Open(),[Text.Encoding]::ASCII)
        try { if ($reader.ReadToEnd().Contains('android/webkit/WebView')) { throw 'Unexpected WebView' } }
        finally { $reader.Dispose() }
        foreach ($abi in 'x86_64','arm64-v8a') {
            $lib=$archive.GetEntry("lib/$abi/libblackengine.so")
            $bytes=[byte[]]::new($lib.Length)
            $s=$lib.Open()
            try { $s.ReadExactly($bytes) } finally { $s.Dispose() }
            $expected=$abi -eq 'x86_64' ? 62 : 183
            if ([Convert]::ToHexString($bytes,0,6) -cne '7F454C460201' -or [BitConverter]::ToUInt16($bytes,18) -ne $expected) {
                throw "Bad ELF64 player: $abi"
            }
            $elf=[Text.Encoding]::ASCII.GetString($bytes)
            $jni='Java_com_blackengine_player_ParticleBatch_'
            foreach ($method in 'mode','create','destroy','advance','draw','tick','hash','candidate','space') {
                if ($elf.Contains($jni+$method+[char]0) -ne $enabled) { throw "$abi unexpected JNI coverage: $method in $Mode" }
            }
            if (!$enabled -and $elf.Contains($jni)) { throw "Particle JNI in disabled $abi build" }
        }
    } finally { $archive.Dispose() }
    [pscustomobject]@{
        mode=$Mode;out=$out;apk=$apk;package=$package;sprites=$sprites;canvas=$canvas;enabled=$enabled
        sha256=(Get-FileHash -LiteralPath $apk).Hash
        scene=(Get-FileHash -LiteralPath $options.BaseScene).Hash
    }
}

function New-Reference {
    # Integer VFX1 hash intentionally excludes the presentation space. Neither
    # the Android projection nor a host-side port computes these expectations.
    $ref=[IO.Directory]::CreateDirectory("$run/reference").FullName
    Copy-Item -LiteralPath "$root/src/particles/vfx.wang","$root/src/particles/player_emitter.wang" -Destination $ref
    @'
import "player_emitter.wang" as emitter;
@version("1")
fn main() {
    let e = emitter.create(233, false, 24, 48, 48, 0, 1000, 0, 16758861);
    Io.Println(emitter.hash(e));
    var i: int64 = 0;
    while (i < 1024) {
        i = emitter.advance(e, 1);
        if (i < 0) { return; }
        Io.Println(emitter.hash(e));
    }
}
'@ | Set-Content -LiteralPath "$ref/reference.wang" -Encoding utf8NoBOM
    $values=@(& (Get-Wang) run "$ref/reference.wang")
    if ($LASTEXITCODE -or $values.Count -ne 1025 -or ($values -cnotmatch '^\d+$')) { throw 'Invalid Wang particle reference' }
    $values | Set-Content -LiteralPath "$ref/hashes.txt" -Encoding ascii
    return $values
}

function Get-MuMu {
    $info=& $Manager info -v $Instance | ConvertFrom-Json
    if ($LASTEXITCODE -or $info.error_code -ne 0 -or $info.index -ne $Instance) { throw 'MuMu instance unavailable' }
    return $info
}
function Assert-MuMu {
    $info=Get-MuMu
    if (!$info.is_android_started -or $info.adb_host_ip -ne '127.0.0.1' -or !$info.adb_port -or
        "127.0.0.1:$($info.adb_port)" -cne $serial) { throw 'Local MuMu instance changed' }
}
function Device {
    $result=& $Adb -s $serial @args
    if ($LASTEXITCODE) { throw "ADB failed: $($args -join ' ')" }
    return $result
}
function Foreground([string]$Component) {
    $focus=@(Device shell dumpsys window | Select-String 'mCurrentFocus=')
    return $focus.Count -eq 1 -and $focus[0].Line.Contains($Component)
}
function Wait-Home {
    $watch=[Diagnostics.Stopwatch]::StartNew()
    do {
        if (Foreground "$launcher/") { return }
        Start-Sleep -Milliseconds 500
    } while ($watch.Elapsed.TotalSeconds -lt 15)
    throw 'MuMu is not on its launcher; refusing to interrupt another app'
}
function Check-Installed {
    $base=Device shell pm path $package
    if ($base -isnot [string] -or $base -cnotmatch '^package:(/data/app/[-a-zA-Z0-9_./=~]+/base\.apk)$') {
        throw 'Missing or ambiguous installed APK'
    }
    $sha=((Device shell sha256sum $Matches[1]) -split '\s+')[0]
    if ($sha -ne $case.sha256) { throw 'Not the installed probe; refusing to act' }
}
function Capture-Player {
    if (!(Foreground $component)) { throw 'Particle probe is not foreground' }
    $path="$out/live.png"
    & $Adb -s $serial exec-out screencap -p > $path
    if ($LASTEXITCODE -or !(Foreground $component)) { throw 'Probe screenshot unavailable' }
    $image=[Drawing.Bitmap]::FromFile($path)
    try {
        if ($image.Width -ne $width -or $image.Height -ne $height) { throw 'Screen and GLES sizes differ' }
        $colors=[Collections.Generic.HashSet[int]]::new()
        for ($y=10;$y -lt 90;$y+=2) {
            for ($x=10;$x -lt 90;$x+=2) {
                [void]$colors.Add($image.GetPixel([int]($x*$width/100),[int]($y*$height/100)).ToArgb())
            }
        }
        if ($colors.Count -lt 8) { throw 'Blank gameplay image' }
    } finally { $image.Dispose() }
}

function Check-Vfx {
    $captures=@($lines -cmatch 'VFX frame=')
    $live=@($lines -cmatch 'VFX live frame=')
    if (!$case.enabled) {
        if ($captures.Count -or $live.Count) { throw 'Disabled emitter produced VFX samples' }
        return
    }
    if ($captures.Count -ne 18) { throw "Expected 18 particle probe frames, got $($captures.Count)" }
    if (!($lines -cmatch 'Wang game v0 .*buttons=128 .* frame=8$')) { throw 'Missing actual gameplay reset' }
    $frames=@()
    foreach ($line in $captures) {
        if ($line -cnotmatch 'VFX frame=(\d+) tick=(\d+) active=(\d+) canvas=([01]) hash=(\d+) before=([0-9a-f]{8}) after=([0-9a-f]{8}) changed=(\d+) size=(\d+)x(\d+)$') {
            throw "Malformed VFX readback: $line"
        }
        $f=[ordered]@{frame=[int]$Matches[1];tick=[int]$Matches[2];active=[int]$Matches[3];canvas=[bool][int]$Matches[4]
            hash=$Matches[5];before=$Matches[6];after=$Matches[7];changed=[int]$Matches[8]}
        $i=$frames.Count
        $tick=$i -ge 16 ? 56 : 8*($i%8)
        if ($case.mode -eq 'upgrade2d' -and $tick) { $tick=1 }
        $limit=$tick -eq 0 ? 0 : $tick -le 24 ? 48 : 96
        if ($f.frame -ne $i -or $f.tick -ne $tick -or $f.hash -cne $hashes[$tick] -or $f.canvas -ne $case.canvas -or
            [int]$Matches[9] -ne $width -or [int]$Matches[10] -ne $height -or $f.active -gt $limit) {
            throw "Wrong particle frame, hash or size: $line"
        }
        if (!$tick) {
            if ($f.changed -or $f.before -cne $f.after) { throw "Particles visible after reset: $line" }
        } elseif (!$f.active -or $f.before -ceq $f.after -or $f.changed -lt 2 -or $f.changed -gt $width*$height/4) {
            throw "Missing or implausible particle contribution: $line"
        }
        if ($i -ge 8 -or ($case.mode -eq 'upgrade2d' -and $i -gt 1)) {
            $prev=if ($case.mode -eq 'upgrade2d') { $frames[$tick] }
                  elseif ($i -ge 16) { $frames[15] } else { $frames[$i-8] }
            foreach ($field in 'tick','active','hash','before','after','changed') {
                if ($f[$field] -cne $prev[$field]) { throw "Reset or zero-step redraw changed $field at frame $i" }
            }
        }
        $frames+=$f
    }
    $samples=@{}
    foreach ($line in $live) {
        if ($line -cnotmatch 'VFX live frame=(\d+) tick=(\d+) active=(\d+) canvas=([01]) hash=(\d+) size=(\d+)x(\d+)$') {
            throw "Malformed live VFX: $line"
        }
        $frame=[int]$Matches[1]
        if ($frame -notin 24,119) { continue }
        $tick=[int]$Matches[2]
        if ($samples.ContainsKey($frame) -or $tick -ge $hashes.Count -or $hashes[$tick] -cne $Matches[5] -or
            [int]$Matches[3] -lt 1 -or [int]$Matches[3] -gt 96 -or [bool][int]$Matches[4] -ne $case.canvas -or
            [int]$Matches[6] -ne $width -or [int]$Matches[7] -ne $height) { throw "Wrong live particle hash: $line" }
        $samples[$frame]=$tick
    }
    if ($case.mode -eq 'upgrade2d') {
        if ($samples.Count -ne 2 -or $samples[24] -ne 1 -or $samples[119] -ne 1 -or
            !($lines -cmatch 'Wang GPU sprite .* frame=119 .* tick=1 .* status=1 ')) { throw 'Particle clock ran during upgrade' }
    } elseif ($samples.Count -ne 2 -or $samples[24] -lt 56 -or $samples[119] -le $samples[24]) {
        throw 'Missing resumed VFX tick progress'
    }
    $frames | ConvertTo-Json | Set-Content -LiteralPath "$out/frames.json" -Encoding utf8NoBOM
    $result.liveTicks=@($samples[24],$samples[119])
    $result.changedPixels=@($frames[1..7].changed)
    $result.resetAndHoldVerified=$true
    return $frames
}

function Test-Apk($case) {
    $out=$case.out
    $package=$case.package
    $component="$package/com.blackengine.player.PlayerActivity"
    Assert-MuMu
    Wait-Home
    if ($package -cnotmatch '\Acom\.neko233\.particleprobe\.p[a-f0-9]{24}\.dev\z' -or
        (Get-FileHash -LiteralPath $case.apk).Hash -cne $case.sha256 -or (Device shell pm list packages -u $package)) {
        throw 'Expected an unchanged APK and a new disposable ID'
    }
    $install=Device install $case.apk
    if (!($install -match '^Success')) { throw "MuMu install failed: $install" }
    try {
        Check-Installed
        Wait-Home
        $gameProbe=$case.mode -eq 'upgrade2d' ? 'false' : 'true'
        $liveProbe=$Live ? 'true' : 'false'
        $launch=Device shell am start -W -n $component --ez beProbe true --ez beGameProbe $gameProbe --ez beParticles true --ez beLiveParticles $liveProbe
        if (!($launch -match 'Status: ok')) { throw 'Player launch failed' }
        $appPid=Device shell pidof $package
        if ($appPid -cnotmatch '^\d+$') { throw 'Expected one new player process' }
        $deadline=[datetime]::UtcNow.AddSeconds(90)
        $lines=@()
        do {
            Start-Sleep -Milliseconds 500
            $log=@(Device logcat -d "--pid=$appPid" -s 'BlackEngine:I')
            $log | Set-Content -LiteralPath "$out/renderer.log" -Encoding utf8NoBOM
            if ((Device shell pidof $package) -ne $appPid) { throw "Stopped player: $out/renderer.log" }
            # PID reuse must not make stale logcat samples pass this run.
            $start=$log | Select-String -SimpleMatch "Android identity package=$package " | Select-Object -Last 1
            if ($start) {
                $lines=$log[($start.LineNumber-1)..($log.Count-1)]
                if ($lines -cmatch 'frames=120 avgCpuUs=') { break }
            }
        } while ([datetime]::UtcNow -lt $deadline)
        $timing=$lines -cmatch 'frames=120 avgCpuUs=' | Select-Object -Last 1
        if (!$start -or $timing -cnotmatch 'size=(\d+)x(\d+)$') { throw "Missing startup or frame timing: $out" }
        $width=[int]$Matches[1]; $height=[int]$Matches[2]
        $draw=$case.sprites ? 'pipeline=sprites' : 'triangles=[1-9]\d*'
        $reference=$case.sprites ? 'Wang AOT sprite movement and reset passed' : 'Wang AOT 24 right, pickup and reset passed'
        if ($case.mode -eq 'upgrade2d') { $reference='Wang game v0 .* tick=1 .* status=1 .* frame=1$' }
        $gles=$lines -cmatch "OpenGL ES .* $draw probe=true" | Select-Object -Last 1
        if (!$gles -or !($lines -cmatch $reference) -or !($lines -match "BE2 bundled sha256=$($case.scene) ") -or
            !($lines -cmatch 'Wang AOT behavior vectors passed') -or ($lines -match 'GLES error|AudioTrack v\d+ cue=')) {
            throw "Missing native scene or gameplay verification: $out"
        }
        $readback=@{}
        foreach ($line in $lines) {
            if ($line -cmatch 'Wang AOT tick=(0|24) frame=([0-9a-f]+)') { $readback[$Matches[1]]=$Matches[2] }
        }
        if ($readback.Count -ne 2 -or $readback.'0' -ceq $readback.'24') { throw 'Missing dynamic game readback' }
        $result=[ordered]@{mode=$case.mode;package=$package;pid=[int]$appPid;sha256=$case.sha256;scene=$case.scene
            width=$width;height=$height;gles=$gles;timing=$timing;gameReadback=$readback}
        $frames=@(Check-Vfx)
        Capture-Player
        if ((Device shell pidof $package) -ne $appPid) { throw 'Unexpected player restart' }
        if ($Live) { Test-ParticleFeed }
    } finally {
        Assert-MuMu
        Check-Installed
        $removed=Device uninstall $package
        if (!($removed -match '^Success') -or (Device shell pm list packages $package)) { throw "Failed to remove $package" }
    }
    $result.uninstalled=$true
    $result | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$out/report.json" -Encoding utf8NoBOM
    Write-Host "PASS $($case.mode) $width x $height, VFX samples=$($frames.Count) removed=$package"
    return $result
}

$hashes=@(New-Reference)
if ($Live) {
    $source=[IO.File]::ReadAllText("$run/reference/reference.wang").Replace('233, false','234, true')
    [IO.File]::WriteAllText("$run/reference/updated.wang",$source)
    $replacement=@(& (Get-Wang) run "$run/reference/updated.wang")
    if ($LASTEXITCODE -or $replacement.Count -ne 1025 -or $replacement[8] -eq $hashes[8]) { throw 'Missing second VFX1 reference' }
    $replacement | Set-Content -LiteralPath "$run/reference/updated.txt" -Encoding ascii
}
$modes=$Live ? @('disabled','world3d','canvas2d') : @('disabled','world3d','canvas3d','canvas2d','upgrade2d')
$cases=foreach ($mode in $modes) {
    Write-Host "Building $mode"
    New-Fixture $mode
}
$cases | ConvertTo-Json | Set-Content -LiteralPath "$run/apks.json" -Encoding utf8NoBOM
if ($BuildOnly) { return }
$launched=$false
try {
    if (!(Get-MuMu).is_process_started) {
        $null=& $Manager control -v $Instance launch
        if ($LASTEXITCODE) { throw 'MuMu launch failed' }
        $launched=$true
    }
    $deadline=[datetime]::UtcNow.AddSeconds(100)
    do {
        $info=Get-MuMu
        if ($info.is_android_started) { break }
        Start-Sleep 2
    } while ([datetime]::UtcNow -lt $deadline)
    $serial="127.0.0.1:$($info.adb_port)"
    Assert-MuMu
    $null=& $Adb connect $serial
    if ($LASTEXITCODE -or (Device shell getprop sys.boot_completed) -ne '1') { throw 'MuMu ADB not ready' }
    $homeActivity=Device shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME | Select-Object -Last 1
    if ($homeActivity -cnotmatch '^([A-Za-z0-9_.]+)/') { throw 'Cannot identify home activity' }
    $launcher=$Matches[1]
    $results=foreach ($case in $cases) { Test-Apk $case }
    if (!$Live) {
        $world=Get-Content "$run/world3d/frames.json" -Raw | ConvertFrom-Json
        $canvas=Get-Content "$run/canvas3d/frames.json" -Raw | ConvertFrom-Json
        foreach ($i in 0..17) {
            if ($world[$i].before -cne $canvas[$i].before -or $world[$i].hash -cne $canvas[$i].hash -or
                ($world[$i].tick -and $world[$i].after -ceq $canvas[$i].after)) {
                throw "World and Canvas must change only the particle pass, not gameplay or VFX1 hash (frame $i)"
            }
        }
    }
    [ordered]@{device=$serial;instance=$Instance;reference='reference/hashes.txt';results=$results} |
        ConvertTo-Json -Depth 6 | Set-Content -LiteralPath "$run/summary.json" -Encoding utf8NoBOM
    Write-Host "Verified $run/summary.json"
} finally {
    # Never close a pre-existing instance, or one that somebody is using.
    if ($launched -and $launcher) {
        try {
            Assert-MuMu
            Wait-Home
            $null=& $Manager control -v $Instance shutdown
            if ($LASTEXITCODE) { throw 'MuMu shutdown failed' }
        } catch { Write-Warning "MuMu left open: $_" }
    }
}
