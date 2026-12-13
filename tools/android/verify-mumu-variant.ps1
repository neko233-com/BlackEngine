#requires -Version 7.5
# Offline reference-only test. Does not accept an arbitrary .so or execution path.
param(
    [ValidateSet('demo2d','demo3d')][string]$Profile='demo2d',
    [string]$Manager='C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance=0,
    [string]$Adb='adb.exe'
)
$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../..").Path
$info=(& $Manager info -v $Instance | Out-String) | ConvertFrom-Json
if ($LASTEXITCODE -or $info.index -ne $Instance -or !$info.is_android_started -or
    $info.adb_host_ip -ne '127.0.0.1' -or !$info.adb_port) { throw 'Start the selected MuMu instance first' }
$serial="127.0.0.1:$($info.adb_port)"
& $Adb connect $serial
if ($LASTEXITCODE) { throw 'MuMu ADB connection failed' }
$id=[guid]::NewGuid().ToString('N')
$out=[IO.Directory]::CreateDirectory("$root/build/android-variant/$id/$Profile").FullName
"Evidence: $out"
$package='com.neko233.variantprobe.p'+$id.Substring(0,24)
$component="$package/com.blackengine.player.PlayerActivity"
$sprites=$Profile -eq 'demo2d'
$project=$sprites ? "$root/build/garden-v2" : "$root/build/islands"
$plan=& "$root/tools/cook-graph.ps1" -Graph "$project/assets/game.graph.json" -Cache "$out/cache"
$mesh=$plan.Assets[$plan.Slots.main.scene].Path
$texture=$plan.Assets[$plan.Slots.main.texture].Path
foreach ($dir in 'primary','alternate') {
    $stage=[IO.Directory]::CreateDirectory("$out/$dir").FullName
    Copy-Item -LiteralPath "$root/wang.toml" -Destination $stage
    Copy-Item -LiteralPath "$root/src" -Destination $stage -Recurse
    & "$root/tools/stage-game.ps1" -Project $project -Stage $stage -Entry "$stage/src/player_geometry.wang" -Speed 1
}
$source="$out/alternate/src/project/gameplay.wang"
$text=[IO.File]::ReadAllText($source)
if ([regex]::Matches($text,'s\.score as float64').Count -ne 1) { throw 'Unknown reference Wang game' }
[IO.File]::WriteAllText($source,$text.Replace('s.score as float64','(s.score as float64) + 700.0'))
$opts=@{
    VersionName='1.0.0'
    Package=$package;OutDir=$out;BaseScene=$mesh;BaseTexture=$texture;Game=$true;Sprites=$sprites
    Entry="$out/primary/src/player_geometry.wang"
    ProbeVariantEntry="$out/alternate/src/player_geometry.wang"
}
& "$root/tools/pack-apk.wang.ps1" @opts *> "$out/build.log"
$apk="$out/blackengine-game.apk"
$zip=[IO.Compression.ZipFile]::OpenRead($apk)
try {
    foreach ($abi in 'x86_64','arm64-v8a') {
        if (!$zip.GetEntry("lib/$abi/libbevariant.so")) { throw "No variant $abi" }
    }
} finally { $zip.Dispose() }
$found=& $Adb -s $serial shell pm list packages $package
if ($found -or $LASTEXITCODE) { throw 'Expected unused temporary app ID' }
& $Adb -s $serial install $apk
if ($LASTEXITCODE) { throw 'Temporary app did not install' }
try {
    & "$PSScriptRoot/verify-mumu.ps1" -Manager $Manager -Instance $Instance -Adb $Adb -Package $package -Apk $apk -Installed -EvidenceDir $out -Game -Sprites:$sprites > "$out/verify.log"
    . "$PSScriptRoot/tests/mumu-helpers.ps1"
    $appPid=$report.processId
    Invoke-TestInput keyevent KEYCODE_D
    Wait-Log 'BELogProbe bytes=5242880 utf8=7 date=1 process=1 retained=8 unrelated=1 ioFailure=1 production=1'
    Wait-Log 'BEVariant accepted delta=700 .* exact=1'
    Capture 'alternate'
    Wait-Log 'BEVariant rejected corrupt .* unchanged=1'
    Wait-Log 'BEVariant accepted delta=-700 .* exact=1'
    Capture 'restored'
    if ((Device shell pidof $package) -ne $appPid) { throw 'Unexpected process restart' }
    "Packaged native transfer $Profile passed, same PID $appPid"
} finally {
    if ($appPid) { & $Adb -s $serial logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Set-Content "$out/live.log" }
    & $Adb -s $serial uninstall $package
}
