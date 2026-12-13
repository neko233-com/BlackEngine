#requires -Version 7.5
# Offline app installations with fresh IDs. No project app is replaced or cleared.
param(
    [ValidateRange(1000,216000)][int]$Frames=1800,
    [ValidateSet('both','demo2d','demo3d')][string]$Template='both',
    [string]$SpritesProject="$PSScriptRoot/../../build/garden-v2",
    [string]$WorldProject="$PSScriptRoot/../../build/islands",
    [string]$Manager='C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance=0,
    [string]$Adb='adb.exe'
)
$ErrorActionPreference = 'Stop'
$root = (Get-Item "$PSScriptRoot/../..").FullName
. "$root/tools/wang.ps1"
if (!$env:WANG_EXE) { $env:WANG_EXE = (Get-Item "$root/../wang/target/release/wang.exe").FullName }
$compiler = (Get-FileHash -LiteralPath (Get-Wang)).Hash
$run = [IO.Directory]::CreateDirectory("$root/build/android-frames/$([guid]::NewGuid().ToString('N'))").FullName
"Output: $run"

function Device {
    $result = & $Adb -s $serial @args
    if ($LASTEXITCODE) { throw "ADB failed: $($args -join ' ')" }
    return $result
}
function Get-Serial {
    $info = & $Manager info -v $Instance | ConvertFrom-Json
    if ($LASTEXITCODE -or $info.error_code -ne 0 -or $info.index -ne $Instance -or !$info.is_android_started -or
        $info.adb_host_ip -ne '127.0.0.1' -or !$info.adb_port) { throw 'Start the requested local MuMu instance first' }
    $endpoint = "127.0.0.1:$($info.adb_port)"
    $null = & $Adb connect $endpoint
    if ($LASTEXITCODE) { throw 'ADB connect failed' }
    return $endpoint
}
function Build-Probe {
    $identity = & "$root/tools/player-identity.ps1" -Project $project -RequireGraph
    $settings = & "$root/tools/read-game-settings.ps1" -Project $project
    $meta = Get-Content -LiteralPath "$project/blackengine.project.json" -Raw | ConvertFrom-Json
    if ($meta.template -cne $kind -or $settings.speed -ne 1 -or $settings.palette -ne 0) {
        throw 'Expected the stock gameplay settings (speed 1, palette 0) and matching template'
    }
    $plan = & "$root/tools/cook-graph.ps1" -Graph "$project/assets/game.graph.json" -Cache "$out/cache"
    $stage = [IO.Directory]::CreateDirectory("$out/stage").FullName
    Copy-Item -LiteralPath "$root/wang.toml" -Destination $stage
    Copy-Item -LiteralPath "$root/src" -Destination $stage -Recurse
    $entry = "$stage/src/player_geometry.wang"
    & "$root/tools/stage-game.ps1" -Project $project -Stage $stage -Entry $entry -Speed $settings.speed
    $options = @{
        Package=$package; Label="Frame probe $kind"; VersionCode=$identity.build; VersionName=$identity.version
        BaseScene=$plan.Assets[$plan.Slots.main.scene].Path
        BaseTexture=$plan.Assets[$plan.Slots.main.texture].Path
        BaseAudio=$plan.Assets[$plan.Slots.main.audio].Path
        Game=$true; Sprites=($kind -ceq 'demo2d'); Entry=$entry
        Width=$settings.width; Height=$settings.height; OutDir=$out; MeasureFrames=$Frames
    }
    & "$root/tools/pack-apk.wang.ps1" @options
}
function Save-Evidence {
    $focus = Device shell dumpsys window | Select-String 'mCurrentFocus='
    if (!($focus -match [regex]::Escape($component))) { throw 'Player is not in the foreground' }
    $name = $kind -ceq 'demo2d' ? 'garden.png' : 'islands.png'
    if ($result.evidence -cne $name) { throw 'Unexpected evidence filename' }
    & $Adb -s $serial exec-out screencap -p > "$out/$name"
    if ($LASTEXITCODE) { throw 'Screenshot capture failed' }
    $bitmap = [Drawing.Bitmap]::FromFile("$out/$name")
    try {
        if ($bitmap.Width -ne $result.width -or $bitmap.Height -ne $result.height) { throw 'Screen and GLES sizes differ' }
        $colors = [Collections.Generic.HashSet[int]]::new()
        for ($y=10;$y -lt 90;$y+=2) {
            for ($x=10;$x -lt 90;$x+=2) {
                $p = $bitmap.GetPixel([int]($x*$bitmap.Width/100),[int]($y*$bitmap.Height/100))
                [void]$colors.Add($p.ToArgb())
            }
        }
        if ($colors.Count -lt 8) { throw 'Blank or unexpectedly flat gameplay image' }
    } finally { $bitmap.Dispose() }
}
function Test-Report {
    if ($result.format -cne 'be.frame/1' -or $result.applicationId -cne $package -or $result.platform -cne 'android' -or
        $result.template -cne $kind -or !$result.renderer -or $result.frames -ne $Frames -or $result.warmup -ne 120 -or
        $result.samplesMs.Count -ne $Frames -or $result.cpuMs.Count -ne $Frames -or $result.memoryBytes.Count -ne 3 -or
        $result.movingFrames -lt 30 -or $result.resets -lt 1 -or ($kind -eq 'demo3d' -and $result.pickups -lt 1)) {
        throw 'Invalid measurement or inactive game'
    }
    $total=0.0
    foreach ($sample in $result.samplesMs) {
        if ($sample -le 0 -or ![double]::IsFinite($sample)) { throw 'Invalid callback sample' }
        $total += $sample
    }
    if ([Math]::Abs($total-$result.durationMs) -gt 0.01 -or ($result.memoryBytes | Where-Object { $_ -le 0 })) {
        throw 'Callback duration or memory mismatch'
    }
}
foreach ($kind in 'demo2d','demo3d') {
    if ($Template -ne 'both' -and $kind -ne $Template) { continue }
    $project = (Get-Item -LiteralPath ($kind -eq 'demo2d' ? $SpritesProject : $WorldProject)).FullName
    $package = 'com.neko233.frameprobe.p' + [guid]::NewGuid().ToString('N').Substring(0,24)
    $component = "$package/com.blackengine.player.FrameActivity"
    $out = [IO.Directory]::CreateDirectory("$run/$kind").FullName
    $serial = Get-Serial
    Build-Probe
    if ($compiler -ne (Get-FileHash -LiteralPath (Get-Wang)).Hash) { throw 'Wang compiler changed during measurement' }
    $apk = "$out/blackengine-game.apk"
    $zip = [IO.Compression.ZipFile]::OpenRead($apk)
    try {
        if (!$zip.GetEntry("lib/x86_64/libblackengine.so") -or !$zip.GetEntry("lib/arm64-v8a/libblackengine.so") -or
            $zip.Entries.FullName -match '\.(wasm|html?|m?js)$') { throw 'Expected a native dual-ABI player' }
        $dex = [IO.StreamReader]::new($zip.GetEntry('classes.dex').Open(),[Text.Encoding]::ASCII)
        try {
            $text = $dex.ReadToEnd()
            if ($text -notmatch 'Lcom/blackengine/player/FrameActivity;' -or $text -match 'android/webkit/WebView') {
                throw 'Missing isolated probe or unexpected WebView'
            }
        } finally { $dex.Dispose() }
    } finally { $zip.Dispose() }
    $sha = (Get-FileHash -LiteralPath $apk).Hash
    if ($serial -ne (Get-Serial) -or (Device shell getprop sys.boot_completed) -ne '1') { throw 'MuMu instance changed' }
    if (Device shell pm list packages $package) { throw 'Refusing to replace an installed application' }
    $install = Device install $apk
    if (!($install -match '^Success')) { throw "MuMu install failed: $install" }
    try {
        $path = Device shell pm path $package
        if ($path -notmatch '^package:(/data/app/[-a-zA-Z0-9_./=~]+/base\.apk)$') { throw 'No installed APK' }
        $installed = ((Device shell sha256sum $Matches[1]) -split '\s+')[0]
        if ($installed -ne $sha) { throw 'Installed APK digest differs' }
        $launch = Device shell am start -W -n $component --ez beProbe true
        if (!($launch -match 'Status: ok')) { throw 'Frame probe launch failed' }
        $processId = Device shell pidof $package
        if (!$processId) { throw 'Player exited on launch' }
        $deadline = [datetime]::UtcNow.AddSeconds(60+$Frames/10)
        do {
            Start-Sleep -Milliseconds 1500
            $log = Device logcat -d "--pid=$processId" -s 'BlackEngine:I' 'AndroidRuntime:E'
            if (!$first -and $log -match 'Wang AOT tick=24 frame=') { $first = $log }
            if ($log -match 'Frame probe complete:' -or $log -match 'FATAL EXCEPTION') { break }
        } while ([datetime]::UtcNow -lt $deadline)
        $log | Set-Content "$out/device.log" -Encoding utf8NoBOM
        $hashes = foreach ($line in $log) {
            if ($line -match 'Wang AOT tick=(0|24) frame=([a-f0-9]+)') { $Matches[2] }
        }
        if (!($log -match "Frame probe complete: samples=$Frames ") -or !($log -match 'OpenGL ES .* probe=true') -or
            @($hashes | Sort-Object -Unique).Count -ne 2 -or (Device shell pidof $package) -ne $processId) {
            throw "Missing native draw, changing GPU readback or complete process: $out/device.log"
        }
        Device pull "/sdcard/Android/data/$package/files/frames.json" "$out/device-samples.txt"
        $result = Get-Content -LiteralPath "$out/device-samples.txt" -Raw | ConvertFrom-Json -AsHashtable
        Test-Report
        Save-Evidence
        $result.device = $serial
        $result.processId = [int]$processId
        $result.compiledBySha256 = $compiler
        $result.apkSha256 = $sha
        $result.installedSha256 = $installed
        $result.readbacks = $hashes
        $result.android = Device shell getprop ro.build.version.release
        $result.abi = Device shell getprop ro.product.cpu.abi
        $result | ConvertTo-Json -Compress -Depth 4 | Set-Content -LiteralPath "$out/report.json" -Encoding utf8NoBOM
        $sorted = [double[]]$result.samplesMs
        [Array]::Sort($sorted)
        "$kind frames=$Frames ms=$($result.durationMs) p50=$($sorted[[Math]::Ceiling($Frames*.5)-1]) p95=$($sorted[[Math]::Ceiling($Frames*.95)-1]) p99=$($sorted[[Math]::Ceiling($Frames*.99)-1]) PSS=$($result.memoryBytes -join ',') moved=$($result.movingFrames) resets=$($result.resets)"
    } finally {
        Device uninstall $package
    }
}
