#requires -Version 7.5
# Offline, disposable templates and MuMu 0 only. Never replace an app, clear
# logcat, capture the desktop, or send global input to reach the launcher.
param(
    [string]$Manager='C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [string]$Adb='adb.exe',
    [switch]$BuildOnly
)
$ErrorActionPreference='Stop'
$root=(Get-Item "$PSScriptRoot/../..").FullName
. "$root/tools/wang.ps1"
if (!$env:WANG_EXE) { $env:WANG_EXE=(Get-Item "$root/../wang/target/release/wang.exe").FullName }
$compiler=(Get-FileHash -LiteralPath (Get-Wang)).Hash
$run=[IO.Directory]::CreateDirectory("$root/build/android-post/$([guid]::NewGuid().ToString('N'))").FullName
Write-Host "MuMu post evidence: $run"

function Assert-ProbeApk($apk,$package,$enabled) {
    $zip=[IO.Compression.ZipFile]::OpenRead($apk)
    try {
        $reader=[IO.StreamReader]::new($zip.GetEntry('assets/player.identity.json').Open())
        try { $identity=$reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
        if ($identity.applicationId -cne $package -or $zip.Entries.FullName -match '\.(wasm|html?|m?js)$' -or
            !$zip.GetEntry('lib/x86_64/libblackengine.so') -or !$zip.GetEntry('lib/arm64-v8a/libblackengine.so')) {
            throw "Expected an isolated dual-ABI native APK: $apk"
        }
        $reader=[IO.StreamReader]::new($zip.GetEntry('classes.dex').Open(),[Text.Encoding]::ASCII)
        try { $dex=$reader.ReadToEnd() } finally { $reader.Dispose() }
        if ($dex.Contains('android/webkit/WebView') -or !$dex.Contains('Lcom/blackengine/player/PostProbe;') -or
            !$dex.Contains('Lcom/blackengine/player/ParticleBatch;') -or
            $dex.Contains('Lcom/blackengine/player/PostPass;') -ne $enabled -or
            [bool]$zip.GetEntry('assets/post.vert') -ne $enabled -or
            [bool]$zip.GetEntry('assets/post.frag') -ne $enabled) {
            throw "Unexpected probe, post shaders or runtime: $apk"
        }
    } finally { $zip.Dispose() }
}

function New-Probes($template) {
    $dir=[IO.Directory]::CreateDirectory("$run/$template").FullName
    $project="$dir/project"
    $sprites=$template -ceq 'demo2d'
    & "$root/tools/templates.ps1" -Action Create -Id $template -ScenePreset gameplay -Project $project *> "$dir/create.log"
    $asset="$project/assets/post.json"
    if (Test-Path -LiteralPath $asset) { throw 'Expected an ungraded template' }
    [ordered]@{
        format='blackengine.particles/1';enabled=$true;canvas=$sprites
        seed=233;count=48;life=48;interval=24;x=0;y=1000;z=0;rgb='FFB84D'
    } | ConvertTo-Json | Set-Content -LiteralPath "$project/assets/particles.json" -Encoding utf8NoBOM
    $plan=& "$root/tools/cook-graph.ps1" -Graph "$project/assets/game.graph.json" -Cache "$dir/cache"
    $stage=[IO.Directory]::CreateDirectory("$dir/stage").FullName
    Copy-Item -LiteralPath "$root/wang.toml","$root/src" -Destination $stage -Recurse
    $entry="$stage/src/player_geometry.wang"
    & "$root/tools/stage-game.ps1" -Project $project -Stage $stage -Entry $entry -Speed 1 *> "$dir/stage.log"
    foreach ($mode in 'missing','off','on') {
        Write-Host "Packaging $template $mode"
        $out=[IO.Directory]::CreateDirectory("$dir/$mode").FullName
        $package='com.neko233.postprobe.p'+[guid]::NewGuid().ToString('N').Substring(0,24)
        if ($mode -ne 'missing') {
            [ordered]@{
                format='be.post/1';enabled=($mode -eq 'on');brightness=13;contrast=272;saturation=181
                vignette_strength=144;vignette_radius=83;bloom_threshold=122;bloom_strength=117;tonemap=$true
            } | ConvertTo-Json | Set-Content -LiteralPath $asset -Encoding utf8NoBOM
            Copy-Item -LiteralPath $asset -Destination $out
        }
        $digest=$null
        $null=& "$root/tools/read-post-settings.ps1" -Project $project -Digest ([ref]$digest)
        $options=@{
            Game=$true; Sprites=$sprites; Entry=$entry; Project=$project; OutDir=$out
            Package=$package; VersionName='1.0.0'; Label="Post probe $template $mode"
            BaseScene=$plan.Assets[$plan.Slots.main.scene].Path
            BaseTexture=$plan.Assets[$plan.Slots.main.texture].Path
            PostProbe=$true; PostDigest=[string]$digest
        }
        & "$root/tools/pack-apk.wang.ps1" @options *> "$out/build.log"
        $apk="$out/blackengine-game.apk"
        Assert-ProbeApk $apk $package ($mode -eq 'on')
        [pscustomobject]@{
            template=$template;mode=$mode;package=$package;apk=$apk;out=$out;postDigest=$digest
            sha256=(Get-FileHash -LiteralPath $apk).Hash;scene=(Get-FileHash -LiteralPath $options.BaseScene).Hash
        }
    }
}

function Get-MuMu {
    $info=& $Manager info -v 0 | ConvertFrom-Json
    if ($LASTEXITCODE -or $info.error_code -ne 0 -or $info.index -ne 0) { throw 'MuMu 0 unavailable' }
    return $info
}
function Assert-MuMu {
    $info=Get-MuMu
    if (!$info.is_android_started -or $info.adb_host_ip -cne '127.0.0.1' -or
        $info.adb_port -notmatch '^[1-9]\d{0,4}$' -or "127.0.0.1:$($info.adb_port)" -cne $serial) {
        throw 'Expected unchanged local MuMu 0'
    }
}
function Device {
    $result=& $Adb -s $serial @args
    if ($LASTEXITCODE) { throw "ADB failed: $($args[0])" }
    return $result
}
function Wait-Home {
    $watch=[Diagnostics.Stopwatch]::StartNew()
    do {
        $focus=@(Device shell dumpsys window | Select-String 'mCurrentFocus=')
        if ($focus.Count -eq 1 -and $focus[0].Line.Contains(" $launcher/")) { return }
        Start-Sleep -Milliseconds 500
    } while ($watch.Elapsed.TotalSeconds -lt 15)
    throw 'MuMu is not on its launcher; refusing to interrupt another app'
}
function Assert-Installed {
    Assert-MuMu
    $base=Device shell pm path $package
    if ($base -isnot [string] -or $base -cnotmatch '^package:(/data/app/[-a-zA-Z0-9_./=~]+/base\.apk)$' -or
        ((Device shell sha256sum $Matches[1]) -split '\s+')[0] -ne $case.sha256) {
        throw "Unexpected installed APK; refusing to act on $package"
    }
}

function Test-Probe($case) {
    $package=$case.package
    $out=$case.out
    $component="$package/com.blackengine.player.PlayerActivity"
    Assert-MuMu
    Wait-Home
    if ($package -cnotmatch '\Acom\.neko233\.postprobe\.p[a-f0-9]{24}\z' -or
        (Get-FileHash -LiteralPath $case.apk).Hash -cne $case.sha256 -or (Device shell pm list packages -u $package)) {
        throw 'Expected an unchanged APK and unused disposable package'
    }
    # -R also refuses replacement if another install races the preflight.
    if (!((Device install -R $case.apk) -match '^Success')) { throw 'MuMu install failed' }
    try {
        Assert-Installed
        Wait-Home
        $launch=Device shell am start -W -n $component --ez beProbe true
        if (!($launch -match 'Status: ok')) { throw 'Player launch failed' }
        $appPid=Device shell pidof $package
        if ($appPid -isnot [string] -or $appPid -cnotmatch '^\d+$') { throw 'Expected one player process' }
        $deadline=[datetime]::UtcNow.AddSeconds(75)
        $lines=@()
        do {
            Start-Sleep -Milliseconds 500
            $log=@(Device logcat -d "--pid=$appPid" -s 'BlackEngine:I')
            $start=$log | Select-String -SimpleMatch "Android identity package=$package " | Select-Object -Last 1
            if ($start) {
                $lines=$log[($start.LineNumber-1)..($log.Count-1)]
                $lines | Set-Content -LiteralPath "$out/renderer.log" -Encoding utf8NoBOM
            }
            if ((Device shell pidof $package) -ne $appPid) { throw "Player stopped: $out" }
            if ($lines -cmatch 'Wang AOT tick=24 frame=') { break }
        } while ([datetime]::UtcNow -lt $deadline)
        $draw=$case.template -ceq 'demo2d' ? 'pipeline=sprites' : 'triangles=[1-9]\d*'
        $gles=$lines -cmatch "OpenGL ES .* $draw probe=true" | Select-Object -Last 1
        $frames=@($lines -cmatch 'Post probe frame=')
        if (!$gles -or !($lines -match "BE2 bundled sha256=$($case.scene) ") -or
            !($lines -cmatch 'Wang AOT behavior vectors passed') -or !($lines -cmatch 'Wang AOT tick=24 frame=') -or
            ($lines -match 'GLES error') -or $frames.Count -ne 2 -or
            $frames[0] -cnotmatch 'Post probe frame=8 size=(\d+)x(\d+)$') {
            throw "Missing native scene or readback: $out"
        }
        $width=[int]$Matches[1]; $height=[int]$Matches[2]
        if (!$frames[1].EndsWith("Post probe frame=24 size=$($width)x$height")) { throw 'Probe surface changed' }
        Assert-Installed
        foreach ($frame in 8,24) {
            $remote="/sdcard/Android/data/$package/files/post-$frame.rgba"
            $local="$out/post-$frame.rgba"
            $null=Device pull $remote $local
            if ((Get-Item -LiteralPath $local).Length -ne 12L*$width*$height -or
                ((Device shell sha256sum $remote) -split '\s+')[0] -ne (Get-FileHash -LiteralPath $local).Hash) {
                throw "Incomplete GPU readback: $local"
            }
        }
        if ((Device shell pidof $package) -ne $appPid) { throw 'Player restarted' }
    } finally {
        Assert-Installed
        if (!((Device uninstall $package) -match '^Success') -or (Device shell pm list packages $package)) {
            throw "Failed to remove $package"
        }
    }
    Write-Host "Captured $($case.template) $($case.mode) $($width)x$height; removed $package"
    [pscustomobject]@{mode=$case.mode;package=$package;sha256=$case.sha256;pid=[int]$appPid;gles=$gles
        width=$width;height=$height;uninstalled=$true}
}

$cases=foreach ($template in 'demo2d','demo3d') { New-Probes $template }
if ($cases.Count -ne 6 -or (Get-FileHash -LiteralPath (Get-Wang)).Hash -ne $compiler) {
    throw 'Incomplete APK set or changed compiler'
}
$cases | ConvertTo-Json | Set-Content -LiteralPath "$run/apks.json" -Encoding utf8NoBOM
if ($BuildOnly) { return }
$null=Get-Command node -CommandType Application
$launched=$false
try {
    if (!(Get-MuMu).is_process_started) {
        $null=& $Manager control -v 0 launch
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
    if ($homeActivity -cnotmatch '^([A-Za-z0-9_.]+)/') { throw 'Cannot identify launcher' }
    $launcher=$Matches[1]
    $results=foreach ($template in 'demo2d','demo3d') {
        $variants=@(foreach ($case in $cases) { if ($case.template -ceq $template) { Test-Probe $case } })
        if (($variants.width | Sort-Object -Unique).Count -ne 1 -or ($variants.height | Sort-Object -Unique).Count -ne 1) {
            throw "Viewport changed across $template probes"
        }
        $json=& node "$PSScriptRoot/tests/compare-post.mjs" "$run/$template" $variants[0].width $variants[0].height
        if ($LASTEXITCODE -or !$json) { throw "Post CPU reference failed: $run/$template" }
        $frames=$json | ConvertFrom-Json
        Write-Host "PASS $template frames 8/24; max channel errors: $($frames.maxChannel -join ', ')"
        [ordered]@{template=$template;variants=$variants;frames=$frames}
    }
    [ordered]@{format='be.android-post-test/1';instance=0;device=$serial;compiler=$compiler;results=$results} |
        ConvertTo-Json -Depth 7 | Set-Content -LiteralPath "$run/summary.json" -Encoding utf8NoBOM
    Write-Host "Verified $run/summary.json"
} finally {
    if ($launched -and $launcher) {
        try {
            Assert-MuMu
            Wait-Home
            $null=& $Manager control -v 0 shutdown
            if ($LASTEXITCODE) { throw 'MuMu shutdown failed' }
        } catch { Write-Warning "MuMu left open: $_" }
    }
}
