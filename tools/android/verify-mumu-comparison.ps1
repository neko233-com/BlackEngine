#requires -Version 7.5
# A, B and the APK are scratch products. Never replace the actual project's package.
param(
    [ValidateSet('demo3d','demo2d')][string]$Template='demo3d',
    [switch]$Invalid,
    [string]$Manager='C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance=0,
    [string]$Adb='adb.exe'
)
$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../..").Path
$id=[guid]::NewGuid().ToString('N')
$out=[IO.Directory]::CreateDirectory("$root/build/comparison-checks/$id").FullName
$dest="$root/build/android-preview/$id"
$sprites=$Template -eq 'demo2d'
"Evidence: $out"
& "$root/tools/new-framework-game.ps1" -Project "$out/A" -Template $Template > "$out/create.log"
Copy-Item -LiteralPath "$out/A" -Destination "$out/B" -Recurse
function Edit-B([string]$file,[string]$before,[string]$after) {
    $path="$out/B/$file"
    $text=[IO.File]::ReadAllText($path)
    if ($text.Split($before).Length -ne 2) { throw "Unexpected fixture source: $file" }
    [IO.File]::WriteAllText($path,$text.Replace($before,$after))
}
Edit-B 'vendor/Framework233-BlackEngine/src/input.wang' 'return keys + ((keys / a) % 2 - (keys / b) % 2) * (b - a);' 'return keys;'
if ($Invalid) {
    # Layout remains compatible, but the candidate violates the 68-float pose contract at trial.
    $pose=$sprites ? 'f' : 'out'
    Edit-B 'src/gameplay.wang' "return $pose;" "if (ticks == 0) { $pose.Clear(); } return $pose;"
}
& "$root/tools/player.ps1" android -PreviewOnly -Project "$out/A" -CompareProject "$out/B" -OutDir $dest > "$out/build.log"
$package="com.neko233.codepreview.p$($id.Substring(0,16)).b$($id.Substring(16))"
$component="$package/com.blackengine.player.PlayerActivity"
$apk="$dest/blackengine-game.apk"
$sha=(Get-FileHash -LiteralPath $apk).Hash
$pair=& "$PSScriptRoot/preview/read-pair.ps1" -Project "$out/A" -CompareProject "$out/B"
$record=Get-Content -Raw -LiteralPath "$dest/comparison.json" | ConvertFrom-Json
if ($record.format -cne 'be.android-comparison/1' -or $record.package -cne $package -or
    $record.project -cne $pair.applicationId -or $record.template -ne $Template -or
    $record.sourceA -cne $pair.sourceA -or $record.sourceB -cne $pair.sourceB -or
    $record.schema -cne $pair.schema -or $record.sha256 -ne $sha) {
    throw 'Comparison build record does not match the original projects or APK'
}
$zip=[IO.Compression.ZipFile]::OpenRead($apk)
try {
    $reader=[IO.StreamReader]::new($zip.GetEntry('assets/player.identity.json').Open())
    try { $identity=$reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
    if ($identity.applicationId -cne $package) { throw 'Not the expected preview package' }
    foreach ($abi in 'x86_64','arm64-v8a') {
        $entry=$zip.GetEntry("lib/$abi/libbevariant.so")
        if (!$entry -or !$entry.Length) { throw "Missing comparison library for $abi" }
    }
} finally { $zip.Dispose() }

function Instance-Info {
    $info=& $Manager info -v $Instance | ConvertFrom-Json
    if ($LASTEXITCODE -or $info.error_code -ne 0 -or $info.index -ne $Instance) { throw 'MuMu instance unavailable' }
    return $info
}
function MuMu-Serial {
    $info=Instance-Info
    if (!$info.is_android_started -or $info.adb_host_ip -ne '127.0.0.1' -or !$info.adb_port) { throw 'MuMu ADB not ready' }
    return "127.0.0.1:$($info.adb_port)"
}
if (!(Instance-Info).is_process_started) {
    & $Manager control -v $Instance launch
    if ($LASTEXITCODE) { throw 'MuMu launch failed' }
}
$deadline=[datetime]::UtcNow.AddSeconds(100)
while (!(Instance-Info).is_android_started -and [datetime]::UtcNow -lt $deadline) { Start-Sleep 2 }
$target=MuMu-Serial
& $Adb connect $target
if ($LASTEXITCODE) { throw 'MuMu connection failed' }
function Target-Adb {
    $result=& $Adb -s $target @args
    if ($LASTEXITCODE) { throw "MuMu ADB failed: $($args[0])" }
    return $result
}
if ((Target-Adb shell getprop sys.boot_completed) -ne '1' -or (Target-Adb shell pm list packages -u $package)) {
    throw 'Device not ready or temporary package already exists'
}

# Consume events in order. A repeated swipe must not be satisfied by an earlier matching log.
function Next-State([string]$kind,[int]$buttons) {
    $deadline=[datetime]::UtcNow.AddSeconds(8)
    do {
        if ((Device shell pidof $package) -ne $appPid) { throw 'Comparison player stopped or restarted' }
        $lines=Device logcat -d "--pid=$appPid" -s 'BlackEngine:I'
        $lines | Set-Content -LiteralPath "$out/touch.log"
        $states=@($lines -cmatch 'BlackEngine: (Wang game v\d+ |BECompare (accepted|rejected) ).*steps=')
        if ($cursor.index -lt $states.Count) {
            $line=$states[$cursor.index++]
            if ($line -cnotmatch "BlackEngine: $kind steps=(\d+) buttons=$buttons x=([-0-9.]+) ") {
                throw "Expected $kind buttons=$buttons, got: $line"
            }
            $step=[long]$Matches[1]
            $x=[double]$Matches[2]
            if ($step -lt $cursor.step -or ($buttons -ne 0 -and $step -eq $cursor.step)) { throw "Stale state: $line" }
            $cursor.step=$step
            if ($sprites) {
                if ($line -notmatch " y=64\.0 tick=$step score=(\d+) status=0 .* kills=(\d+) ") {
                    throw "2D session discontinuity: $line"
                }
                if ([long]$Matches[1] -lt $cursor.score -or [long]$Matches[2] -lt $cursor.kills) {
                    throw "2D progress lost: $line"
                }
                $cursor.score=[long]$Matches[1]
                $cursor.kills=[long]$Matches[2]
            }
            if (!$sprites -and $line -notmatch ' z=0\.0 score=\d+ targets=3 hidden=') { throw "3D session changed: $line" }
            return @{x=$x;line=$line}
        }
        Start-Sleep -Milliseconds 200
    } while ([datetime]::UtcNow -lt $deadline)
    throw "Missing $kind buttons=$buttons; see $out/touch.log"
}
function Move-Player([int]$buttons,[int]$duration) {
    $x1=[int]($w*.10)
    $x2=[int]($w*.38)
    if ($buttons -eq 1) { $x1,$x2=$x2,$x1 }
    $y=[int]($h*.70)
    Invoke-TestInput swipe $x1 $y $x2 $y $duration
    $null=Next-State 'Wang game v0' $buttons
    return Next-State 'Wang game v0' 0
}
function Switch-Player($state,[string]$from,[string]$to) {
    Invoke-TestInput tap ([int]($w*.5)) ([int]($buttonY*$unit))
    $status=$Invalid ? 'rejected' : 'accepted'
    $active=$Invalid ? $from : $to
    $after=Next-State "BECompare $status from=$from active=$active" 0
    if ($after.x -ne $state.x) { throw "Position lost at switch: $($after.line)" }
    if (!$sprites -and $after.line.Split(' x=')[-1] -ne $state.line.Split(' x=')[-1].Split(' frame=')[0]) {
        throw "Lost 3D state: $($after.line)"
    }
    if ($Invalid -and !(Select-String -LiteralPath "$out/touch.log" -Pattern "BEComparison rejected target=$to reason=frame\b")) {
        throw 'Expected a trial-frame refusal'
    }
}

function Measure-Player([string]$name,[double]$x) {
    Start-Sleep -Milliseconds 180
    Capture $name
    $image=[Drawing.Bitmap]::FromFile("$out/$name.png")
    try {
        if ($image.Width -ne $w -or $image.Height -ne $h) { throw 'MuMu viewport changed' }
        $count=0
        if ($sprites) {
            # Follow the project camera. The hero is drawn two world units above its shadow.
            $scale=$h/90
            $view=$w/$scale
            $cx=if ($view -ge 240) { ($view-240)/2+$x } else { [Math]::Min($x,$view/2) }
            foreach ($dx in -20..20) {
                foreach ($dy in -20..20) {
                    $p=$image.GetPixel([int](($cx+$dx*.25)*$scale),[int]((43+$dy*.25)*$scale))
                    if ($p.R -gt 120 -and $p.G -gt 120 -and $p.B -gt 120) { $count++ }
                }
            }
        } else {
            # Robot face above the floor and uncollected targets, away from touch indicators.
            foreach ($dx in -8..8) {
                foreach ($dy in -36..-16) {
                    $p=$image.GetPixel([int]($w*.5+([Math]::Sign($x)*144+$dx)*$unit),[int]($h*.5+$dy*$unit))
                    if ($p.R -gt 135) { $count++ }
                }
            }
        }
        # Inspect a plain area just inside the button, not a glyph. A user must see
        # the active side (teal/purple) or the refusal (red), not just a log line.
        $pill=$image.GetPixel([int]($w*.5),[int](($buttonY-16)*$unit))
        $indicator=if ($pill.R -gt $pill.G+40 -and $pill.R -gt $pill.B+40) { 'rejected' }
            elseif ($pill.B -gt $pill.G+40 -and $pill.B -gt $pill.R+40) { 'B' }
            elseif ($pill.G -gt $pill.R+40 -and $pill.B -gt $pill.R+40) { 'A' }
            else { 'unknown' }
        $expected=if ($name -in 'spawn','a-left') { 'A' } elseif ($Invalid) { 'rejected' }
            elseif ($name -eq 'b-right') { 'B' } else { 'A' }
        $samples[$name]=@{ x=$x; pixels=$count; steps=$cursor.step; indicator=$indicator }
        $samples | ConvertTo-Json | Set-Content "$out/pixels.json"
        if ($indicator -ne $expected) { throw "Expected $expected indicator, got $pill in $name" }
        if ($count -lt 40) { throw "Player missing at x=$x in $name (pixels=$count)" }
    } finally { $image.Dispose() }
}

if (!((Target-Adb install -R $apk) -match '^Success')) { throw 'Temporary APK install failed' }
try {
    & "$PSScriptRoot/verify-mumu.ps1" -Manager $Manager -Instance $Instance -Adb $Adb -Package $package -Apk $apk -EvidenceDir $out -Game -Sprites:$sprites -Installed > "$out/verify.log"
    . "$PSScriptRoot/tests/mumu-helpers.ps1"
    if ($serial -ne $target -or $report.package -cne $package -or $report.installedSha256 -ne $sha) {
        throw 'Unexpected MuMu install or verification target'
    }
    $size=$report.frames | Select-String 'size=(\d+)x(\d+)$' | Select-Object -Last 1
    if (!$size) { throw 'Missing GPU viewport' }
    $w=[int]$size.Matches[0].Groups[1].Value
    $h=[int]$size.Matches[0].Groups[2].Value
    if ($w -lt $h) { throw 'This probe requires landscape MuMu' }
    $unit=$h/420
    $buttonY=$sprites ? 79 : 33
    # Restart after the standard verifier's audio tests. All swipes and switches share this PID.
    $launch=Device shell am start -W -S -n $component --ez beProbe true
    $appPid=Device shell pidof $package
    if (!($launch -match 'Status: ok') -or !$appPid) { throw 'Cannot start comparison player' }
    $cursor=@{index=0;step=-1;score=0;kills=0}
    $samples=[ordered]@{}
    $spawn=Next-State 'Wang game v0' 0
    if ($cursor.step -ne 0 -or $spawn.x -ne ($sprites ? 64 : 0)) { throw 'Unexpected spawn' }
    Wait-Log 'Wang AOT tick=24 frame='
    Measure-Player 'spawn' $spawn.x
    $first=Move-Player 2 1600
    if ($first.x -ne ($sprites ? 16 : -3.1)) { throw "A did not mirror right: $($first.line)" }
    Measure-Player 'a-left' $first.x
    Switch-Player $first 'A' 'B'
    # After refusal A must still map a physical left drag to movement to the right.
    $second=Move-Player ($Invalid ? 1 : 2) ($sprites ? 950 : 2800)
    if ($sprites) {
        if ($second.x -lt 36 -or $second.x -gt 74) { throw "Unexpected sprite movement: $($second.line)" }
    } else {
        if ($second.x -ne 3.1 -or $second.line -notmatch 'score=0 targets=3 hidden=false') { throw "Unexpected robot movement: $($second.line)" }
        Invoke-TestInput tap ([int]($w*.83)) ([int]($h*.60))
        $null=Next-State 'Wang game v0' 64
        $second=Next-State 'Wang game v0' 0
        if ($second.line -notmatch 'score=1 targets=3 hidden=true') { throw "Pickup failed: $($second.line)" }
    }
    Measure-Player ($Invalid ? 'retained-a-right' : 'b-right') $second.x
    if (!$Invalid) { Switch-Player $second 'B' 'A' }
    $last=Move-Player 2 ($sprites ? 1600 : 2800)
    if ($last.x -ne $first.x -or (!$sprites -and $last.line -notmatch 'score=1 targets=3 hidden=true')) {
        throw "A not restored or lost score: $($last.line)"
    }
    Measure-Player 'a-return' $last.x
    if ((Device shell pidof $package) -ne $appPid) { throw 'Player PID changed during comparison' }
} finally {
    if ($target -ne (MuMu-Serial)) { throw 'MuMu target changed; refusing cleanup' }
    $path=Target-Adb shell pm path $package
    if ($path -cnotmatch '^package:(/data/app/[-a-zA-Z0-9_./=~]+/base\.apk)$' -or
        ((Target-Adb shell sha256sum $Matches[1]) -split '\s+')[0] -ne $sha) {
        throw 'Temporary APK identity changed; refusing cleanup'
    }
    if (!((Target-Adb uninstall $package) -match '^Success') -or (Target-Adb shell pm list packages $package)) {
        throw "Failed to remove $package"
    }
}
"MuMu comparison passed: $Template invalid=$Invalid, $package, PID $appPid; temporary app removed."
