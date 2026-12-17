#requires -Version 7.5
# Isolated test of the unmodified demo2d gameplay template. No network or production credentials.
[CmdletBinding(DefaultParameterSetName="Sprites")]
param(
    [Parameter(ParameterSetName="Independent")][switch]$Independent,
    [Parameter(ParameterSetName="Settings")][switch]$Settings,
    [string]$Project = "$PSScriptRoot/../../build/game2d",
    [string]$Manager = 'C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance = 0,
    [string]$Adb = 'adb.exe'
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$run = $Settings ? "android-bpk3" : $Independent ? "android-bep1-channels" : "android-bep1-sprites"
$out = [IO.Directory]::CreateDirectory("$root/build/$run").FullName
$fixture = [IO.Directory]::CreateDirectory((Join-Path $out ([IO.Path]::GetRandomFileName()))).FullName
$Project = (Resolve-Path -LiteralPath $Project).Path
$graph = "$Project/assets/game.graph.json"
$feed = "$fixture/feed"
$spriteScene = (& "$root/tools/read-graph.ps1" -Graph $graph -AssetGroup main).Selected.scene
$plan = & "$root/tools/cook-graph.ps1" -Graph $graph -Cache "$fixture/cache"
$mesh = $plan.Assets[$plan.Slots.main.scene].Path
$atlas = $plan.Assets[$plan.Slots.main.texture].Path
$name = 'com.neko233.blackengine.test' + [guid]::NewGuid().ToString('N').Substring(0,10)
$package = "$name.dev"
$signer = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$fixture/public.der",$signer.ExportSubjectPublicKeyInfo())
    if ($Settings) {
        . "$PSScriptRoot/tests/live-settings.ps1"
        Publish-LiveSettings
    } elseif ($Independent) {
        $bank = $plan.Assets[$plan.Slots.main.audio].Path
        $alternate = $plan.Assets[$plan.Slots.night.texture].Path
        foreach ($version in 1,90,91,2) {
            $options = @{ Signer=$signer; Version=$version; OutDir="$fixture/v$version" }
            if ($version -ne 91) { $options.ApplicationId = $version -eq 90 ? $name : $package }
            & "$root/tools/publish-player.ps1" -Rgb '42DEAD' @options
            & "$root/tools/publish-player.ps1" -Mesh $mesh @options
            & "$root/tools/publish-player.ps1" -Texture ($version -eq 2 ? $alternate : $atlas) @options
            & "$root/tools/publish-player.ps1" -Audio $bank @options
        }
        foreach ($file in 'manifest','scene','texture','audio') {
            $hashes = foreach ($version in 1,90,91) {
                [IO.File]::ReadAllText("$fixture/v$version/$file.txt").Split(':')[2]
            }
            if (($hashes | Sort-Object -Unique).Count -ne 1) { throw 'The scope test must keep payload hashes identical' }
        }
    } else {
        $options = @{ Signer=$signer; ApplicationId=$package; OutDir=$feed }
        & "$root/tools/publish-bundle.ps1" -Graph $graph -Version 1 -CookCache "$fixture/cache" @options
        Copy-Item "$feed/bundle.txt" "$fixture/v1.txt"
        # Only change the default package. Do not change the supplied project.
        $assets = [IO.Directory]::CreateDirectory("$fixture/assets").FullName
        Copy-Item -LiteralPath $spriteScene -Destination $assets
        foreach ($file in 'player.audio.json','sprites.png','sprites-night.png') {
            Copy-Item -LiteralPath "$Project/assets/$file" -Destination $assets
        }
        $night = Get-Content -Raw -LiteralPath $graph | ConvertFrom-Json
        $night.default = 'night'
        $night | ConvertTo-Json -Depth 12 | Set-Content "$assets/night.graph.json" -Encoding utf8NoBOM
        & "$root/tools/publish-bundle.ps1" -Graph "$assets/night.graph.json" -Version 2 -CookCache "$fixture/cache-night" @options
        Copy-Item "$feed/bundle.txt" "$fixture/v2.txt"
        # Valid, signed BTX assets of the same byte length as the atlas, incompatible with the sprite shader.
        $payload = [IO.File]::ReadAllBytes($atlas)
        foreach ($version in 3,4) {
            if ($version -eq 3) {
                [BitConverter]::GetBytes([int]256).CopyTo($payload,4)
                [BitConverter]::GetBytes([int]1024).CopyTo($payload,8)
            } else {
                $payload[3] = 50
                [BitConverter]::GetBytes([uint16]256).CopyTo($payload,4)
                [BitConverter]::GetBytes([uint16]512).CopyTo($payload,6)
                [BitConverter]::GetBytes([int]2).CopyTo($payload,8)
            }
            [IO.File]::WriteAllBytes("$fixture/bad.betex",$payload)
            & "$root/tools/publish-bundle.ps1" -Rgb '42DEAD' -Mesh $mesh -Texture "$fixture/bad.betex" -Version $version @options
            Copy-Item "$feed/bundle.txt" "$fixture/v$version.txt"
        }
    }
} finally { $signer.Dispose() }

$stage = [IO.Directory]::CreateDirectory("$fixture/player").FullName
Copy-Item -LiteralPath "$root/wang.toml" -Destination $stage
Copy-Item -LiteralPath "$root/src" -Destination $stage -Recurse
$entry = "$stage/src/player_geometry.wang"
& "$root/tools/stage-game.ps1" -Project $Project -Stage $stage -Entry $entry -Speed ($Settings ? 2 : 1)
$component = "$package/com.blackengine.player.PlayerActivity"
$remote = "/sdcard/Android/data/$package/files/feed"
& "$root/tools/pack-apk.wang.ps1" -Package $name -OutDir $out -PublicKey "$fixture/public.der" -DevelopmentFeed -Bundle:(!$Independent) -BaseScene $mesh -BaseTexture $atlas -Game -Sprites -Entry $entry
& "$PSScriptRoot/verify-mumu.ps1" -Manager $Manager -Instance $Instance -Adb $Adb -Package $package -Apk "$out/blackengine-game-dev.apk" -EvidenceDir $out -Game -Sprites -ReferenceGame:(!$Settings)
. "$PSScriptRoot/tests/mumu-helpers.ps1"
function Send-Root([int]$Version) {
    Device push "$fixture/v$Version.txt" "$remote/bundle.tmp"
    Device shell mv "$remote/bundle.tmp" "$remote/bundle.txt"
}
function Scene-Pixels([string]$Name) {
    # Color separation of the project-authored floor, not the HUD, independent of small sprite motions.
    $img = [Drawing.Bitmap]::FromFile("$out/$Name.png")
    try {
        $teal = $purple = 0
        for ($y=12;$y -lt 89;$y+=2) {
            for ($x=1;$x -lt 100;$x+=2) {
                $p = $img.GetPixel([int]($img.Width*$x/100),[int]($img.Height*$y/100))
                if ($p.G -gt $p.R + 20 -and $p.B -lt $p.G + 12) { $teal++ }
                if ($p.B -gt $p.G + 18 -and $p.R -gt $p.G) { $purple++ }
            }
        }
        return [pscustomobject]@{name=$Name; teal=$teal; purple=$purple}
    } finally { $img.Dispose() }
}
try {
    $appPid = $report.processId
    $size = $report.frames | Select-String 'size=(\d+)x(\d+)$' | Select-Object -Last 1
    $w = [int]$size.Matches[0].Groups[1].Value
    $h = [int]$size.Matches[0].Groups[2].Value
    Device shell mkdir -p $remote
    Wait-Log ("BEP1 package=" + [regex]::Escape($package) + " cache=.*/no_backup/BEP1")
    if ($Independent) {
        foreach ($version in 1,90,91,2) {
            # Stage then rename the heads last. A transition cannot expose another channel's payload.
            foreach ($file in Get-ChildItem "$fixture/v$version" -File | Where-Object Extension -In '.rgb','.bemesh','.betex','.beaudio') {
                Device push $file.FullName "$remote/$($file.Name)"
            }
            foreach ($file in 'manifest','texture','scene','audio') {
                Device push "$fixture/v$version/$file.txt" "$remote/$file.tmp"
                Device shell mv "$remote/$file.tmp" "$remote/$file.txt"
            }
            foreach ($kind in 'BE1','BE2','BE3','BE5') {
                if ($version -gt 2) {
                    Wait-Log "$kind update unavailable; keeping v1: SecurityException: invalid signature v$version"
                } else {
                    Wait-Log "$kind verified cache version=$version"
                }
            }
            if ($version -le 2) { Wait-Log "BE3 active version=$version size=512x512" }
            Start-Sleep -Milliseconds 150
            Capture "v$version"
        }
        $lines = Device logcat -d "--pid=$appPid" -s 'BlackEngine:I'
        $lines | Set-Content "$out/live.log" -Encoding utf8NoBOM
        if ($lines -match 'verified cache version=9[01]' -or (Device shell pidof $package) -ne $appPid) {
            throw 'A foreign version was accepted or the player restarted'
        }
        Device shell mv $remote "$remote.offline"
        Restart-TestPlayer
        foreach ($kind in 'BE1','BE2','BE3','BE5') {
            Wait-Log "$kind verified cache version=2"
            Wait-Log "$kind update unavailable; keeping v2: FileNotFoundException"
        }
        Wait-Log 'BE3 active version=2 size=512x512'
        Wait-Log 'frames=120 avgCpuUs='
        Capture offline
        Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Set-Content "$out/offline.log" -Encoding utf8NoBOM
        $samples = foreach ($name in 'v1','v90','v91','v2','offline') { Scene-Pixels $name }
        $samples | ConvertTo-Json | Set-Content "$out/pixels.json"
        foreach ($sample in $samples[0..2]) {
            if ($sample.teal -lt 150 -or $sample.teal -le $sample.purple) { throw "Expected retained day atlas in $($sample.name)" }
        }
        foreach ($sample in $samples[3..4]) {
            if ($sample.purple -lt 150 -or $sample.purple -le $sample.teal) { throw "Expected new night atlas in $($sample.name)" }
        }
        'Android BEP1: all four independent channels rejected same-key foreign v90 and unbound v91, then committed and restored v2'
        return
    }
    foreach ($file in Get-ChildItem "$feed" -File | Where-Object Extension -In '.becat','.bechunk') {
        Device push $file.FullName "$remote/$($file.Name)"
    }
    if ($Settings) {
        Test-LiveSettings
        return
    }
    Send-Root 1
    Wait-Log 'BE4 active v1 .*texture=512x512 .*group=main layers=1'
    Invoke-TestInput tap ([int]($w*.965)) ([int]($h*.045))
    Wait-Log 'Wang game v1 .*buttons=128 x=64\.0 '
    Invoke-TestInput swipe ([int]($w*.13)) ([int]($h*.6)) ([int]($w*.43)) ([int]($h*.6)) 650
    Wait-Log 'Wang game v1 .*buttons=0 x=(?:[789]\d|1\d\d)\.'
    Capture moved
    # Reset after the movement check, then let the real unmodified game level up.
    Invoke-TestInput tap ([int]($w*.965)) ([int]($h*.045))
    Wait-Log 'Wang game v1 .*x=64\.0 y=64\.0 tick=\d+ score=[1-9]\d* status=1 level=2' 65
    $paused = Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' |
        Select-String 'Wang game v1 .* (x=64\.0 y=64\.0 tick=\d+ score=\d+ status=1 level=2 hp=\d+ kills=\d+ enemies=\d+ bullets=\d+) frame=' |
        Select-Object -Last 1
    $state = $paused.Matches[0].Groups[1].Value
    Start-Sleep -Milliseconds 200
    Capture upgrade
    Send-Root 2
    Wait-Log 'BE4 active v2 .*texture=512x512 .*group=night layers=1'
    Wait-Log ('Wang game v2 .*' + [regex]::Escape($state) + ' frame=')
    Start-Sleep -Milliseconds 250
    Capture swapped
    Invoke-TestInput tap ([int]($w*.5)) ([int]($h*.5))
    Wait-Log 'Wang game v2 .*buttons=32 .*status=0 level=2'
    Start-Sleep -Milliseconds 300
    Capture night
    Send-Root 3
    Wait-Log 'BE4 rejected update: IllegalArgumentException: sprite atlas'
    Send-Root 4
    Wait-Log 'BE4 transfer v4 '
    Wait-Log 'BE4 rejected update: IllegalArgumentException: sprite atlas'
    Capture retained
    Invoke-TestInput tap ([int]($w*.965)) ([int]($h*.045))
    Wait-Log 'Wang game v2 .*buttons=128 x=64\.0 .*score=0 status=0'
    Start-Sleep -Milliseconds 250
    Capture reset
    if ((Device shell pidof $package) -ne $appPid) { throw 'Player unexpectedly restarted' }
    $lines = Device logcat -d "--pid=$appPid" -s 'BlackEngine:I'
    $lines | Set-Content "$out/live.log" -Encoding utf8NoBOM
    if ($lines -match 'BE4 active v[34]' -or ($lines -match 'BE4 rejected update: IllegalArgumentException: sprite atlas').Count -lt 2) {
        throw 'Invalid atlas not rejected'
    }
    Device shell mv $remote "$remote.offline"
    Restart-TestPlayer
    Wait-Log 'BE4 restored v2'
    Wait-Log 'BE4 rejected update: FileNotFoundException'
    Wait-Log 'BE4 active v2 .*texture=512x512 .*group=night layers=1'
    Wait-Log 'frames=120 avgCpuUs='
    Capture offline
    Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Set-Content "$out/offline.log" -Encoding utf8NoBOM
    $samples = foreach ($name in 'moved','night','retained','reset','offline') { Scene-Pixels $name }
    $samples | ConvertTo-Json | Set-Content "$out/pixels.json"
    if ($samples[0].teal -lt 150 -or $samples[0].teal -le $samples[0].purple) { throw 'No day atlas in moving scene' }
    foreach ($sample in $samples[1..4]) {
        if ($sample.purple -lt 150 -or $sample.purple -le $sample.teal) { throw "No night atlas in $($sample.name)" }
    }
    "Android sprites: movement, live atlas, two signed incompatible updates, reset and cold v2 passed"
} finally {
    Device uninstall $package
}
