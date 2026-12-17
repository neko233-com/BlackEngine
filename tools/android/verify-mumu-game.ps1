#requires -Version 7.5
# Reference gameplay project. Publish real BE4 catalogs to one disposable, network-free development package.
param(
    [switch]$AuthorPortrait,
    [string]$Project = "$PSScriptRoot/../../build/game3d",
    [string]$Manager = 'C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance = 0,
    [string]$Adb = 'adb.exe'
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$run = $AuthorPortrait ? "android-bep1-game-portrait" : "android-bep1-game"
$out = [IO.Directory]::CreateDirectory("$root/build/$run").FullName
$fixture = [IO.Directory]::CreateDirectory((Join-Path $out ([IO.Path]::GetRandomFileName()))).FullName
$feed = "$fixture/feed"
$Project = (Resolve-Path -LiteralPath $Project).Path
$graph = "$Project/assets/game.graph.json"
function Publish-Bytes([byte[]]$Bytes,[string]$Extension) {
    $digest = [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($Bytes))
    [IO.File]::WriteAllBytes("$feed/$digest.$Extension",$Bytes)
    return $digest
}
function Publish-Variant([int]$Version,[byte[]]$Payload) {
    $hashes = for ($i=0; $i -lt $Payload.Length; $i+=262144) {
        $part = [byte[]]::new([Math]::Min(262144,$Payload.Length-$i))
        [Buffer]::BlockCopy($Payload,$i,$part,0,$part.Length)
        Publish-Bytes $part bechunk
    }
    $catalog = $rows -creplace '^BPK2:10000:main$','BPK2:10000:night'
    $row = "A:$($nightId):BE2:$($Payload.Length):$($hashes -join ',')"
    $catalog = $catalog -creplace "^A:$($nightId):BE2:.*$",$row
    if ($row -cnotin $catalog) { throw 'Night scene not in signed catalog' }
    $digest = Publish-Bytes ([Text.Encoding]::ASCII.GetBytes(($catalog -join [char]10))) becat
    $message = "BE4:$($Version):$digest"
    $sig = $signer.SignData([Text.Encoding]::ASCII.GetBytes("BEP1:$($package):$message"),'SHA256',[Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    [IO.File]::WriteAllText("$fixture/v$Version.txt",$message + ':' + [Convert]::ToBase64String($sig))
}
$name = 'com.neko233.blackengine.test' + [guid]::NewGuid().ToString('N').Substring(0,10)
$package = "$name.dev"
$signer = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$fixture/public.der",$signer.ExportSubjectPublicKeyInfo())
    & "$root/tools/publish-bundle.ps1" -Graph $graph -Version 1 -Signer $signer -ApplicationId $package -OutDir $feed -CookCache "$fixture/cache"
    Copy-Item "$feed/bundle.txt" "$fixture/v1.txt"
    # Same signed content hashes and key, including identical asset chunks. Neither higher
    # release number may advance the floor when the local final .dev identity differs.
    foreach ($badVersion in 90,91) {
        $scope = $badVersion -eq 90 ? @{ApplicationId=$name} : @{}
        $badDir = "$fixture/wrong-$badVersion"
        & "$root/tools/publish-bundle.ps1" -Graph $graph -Version $badVersion -Signer $signer -OutDir $badDir -CookCache "$fixture/cache" @scope
        Copy-Item "$badDir/bundle.txt" "$fixture/v$badVersion.txt"
        if ([IO.File]::ReadAllText("$fixture/v$badVersion.txt").Split(':')[2] -cne [IO.File]::ReadAllText("$fixture/v1.txt").Split(':')[2]) {
            throw 'Rejection fixture must use the identical catalog digest'
        }
    }
    $rows = Get-Content (Get-ChildItem "$feed/*.becat").FullName
    $plan = & "$root/tools/cook-graph.ps1" -Graph $graph -Cache "$fixture/cache"
    $baseScene = $plan.Assets[$plan.Slots.main.scene].Path
    $baseTexture = $plan.Assets[$plan.Slots.main.texture].Path
    $nightId = $plan.Slots.night.scene
    $main = [IO.File]::ReadAllBytes($baseScene)
    $night = [IO.File]::ReadAllBytes($plan.Assets[$nightId].Path)
    $mainCount = [int](($main.Length/4-21)/33)
    $nightCount = [int](($night.Length/4-21)/33)
    if ([BitConverter]::ToSingle($main,84) -eq -16777216 -or [BitConverter]::ToSingle($night,84) -eq -16777216) {
        throw 'Reference gameplay scenes must not contain behavior tables'
    }
    Publish-Variant 2 $night
    # Re-sign structurally invalid actors, so rejection cannot just be a hash mismatch.
    $bad = $night.Clone()
    [BitConverter]::GetBytes([single](17*1024+256)).CopyTo($bad,31*4)
    Publish-Variant 3 $bad
    [BitConverter]::GetBytes([single](1024+516)).CopyTo($bad,31*4)
    Publish-Variant 4 $bad
    [BitConverter]::GetBytes([single]1280).CopyTo($bad,31*4)
    Publish-Variant 5 $bad
} finally { $signer.Dispose() }

$stage = [IO.Directory]::CreateDirectory("$fixture/player").FullName
Copy-Item -LiteralPath "$root/wang.toml" -Destination $stage
Copy-Item -LiteralPath "$root/src" -Destination $stage -Recurse
$entry = "$stage/src/player_geometry.wang"
& "$root/tools/stage-game.ps1" -Project $Project -Stage $stage -Entry $entry -Speed 1

$component = "$package/com.blackengine.player.PlayerActivity"
if ($AuthorPortrait) {
    # Change the author's Wang code in the isolated staging tree, not the engine or the original project.
    $source = "$stage/src/project/demo3d.wang"
    $text = [IO.File]::ReadAllText($source)
    $edited = $text.Replace('Target { x: 2.2,','Target { x: 0.0,')
    if ($text -ceq $edited) { throw 'Expected reference target not found' }
    [IO.File]::WriteAllText($source,$edited)
    & "$root/tools/pack-apk.wang.ps1" -Package $name -OutDir $out -PublicKey "$fixture/public.der" -DevelopmentFeed -Bundle -BaseScene $baseScene -BaseTexture $baseTexture -Game -Entry $entry -Width 1080 -Height 1920
    & "$PSScriptRoot/verify-mumu.ps1" -Manager $Manager -Instance $Instance -Adb $Adb -Package $package -Apk "$out/blackengine-game-dev.apk" -EvidenceDir $out -Game
    . "$PSScriptRoot/tests/mumu-helpers.ps1"
    try {
        $appPid = $report.processId
        $size = $report.frames | Select-String 'size=(\d+)x(\d+)$' | Select-Object -Last 1
        $w = [int]$size.Matches[0].Groups[1].Value
        $h = [int]$size.Matches[0].Groups[2].Value
        if ($h -le $w) { throw 'Expected a portrait drawable' }
        Invoke-TestInput tap ([int]($w*.8)) ([int]($h*.7))
        Wait-Log 'Wang game v0 .*buttons=64 x=0\.0 z=0\.0 score=1 targets=3 hidden=true'
        Start-Sleep -Milliseconds 200
        Capture collected
        Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Set-Content "$out/live.log" -Encoding utf8NoBOM
        "Android author edit verified: portrait $w x $h, new target collected at spawn"
    } finally { Device uninstall $package }
    return
}
$remote = "/sdcard/Android/data/$package/files/feed"
& "$root/tools/pack-apk.wang.ps1" -Package $name -OutDir $out -PublicKey "$fixture/public.der" -DevelopmentFeed -Bundle -BaseScene $baseScene -BaseTexture $baseTexture -Game -Entry $entry
& "$PSScriptRoot/verify-mumu.ps1" -Manager $Manager -Instance $Instance -Adb $Adb -Package $package -Apk "$out/blackengine-game-dev.apk" -EvidenceDir $out -Game -ReferenceGame
. "$PSScriptRoot/tests/mumu-helpers.ps1"
function Activate([int]$Version,[string]$Expected) {
    Device push "$fixture/v$Version.txt" "$remote/bundle.tmp"
    Device shell mv "$remote/bundle.tmp" "$remote/bundle.txt"
    Wait-Log $Expected
}
# Probe only the 3D play field. The HUD and controls cannot satisfy these checks.
# Reference game, 44 degree FOV: the first target center is at (+102,-11)/420.
function Sample-Game([string]$Name) {
    $image = [Drawing.Bitmap]::FromFile("$out/$Name.png")
    try {
        $gem = $center = $right = $deck = 0
        foreach ($y in -20..0) {
            foreach ($x in -8..8) {
                $py = [int]($h*.5+$y*$unit)
                $p = $image.GetPixel([int]($w*.5+(102+$x)*$unit),$py)
                if ($x -lt 5 -and $p.R -gt 125 -and $p.G -gt 65) { $gem++ }
                $py = [int]($h*.5+($y-16)*$unit)
                $p = $image.GetPixel([int]($w*.5+$x*$unit),$py)
                if ($p.R -gt 135) { $center++ }
                $p = $image.GetPixel([int]($w*.5+(144+$x)*$unit),$py)
                if ($p.R -gt 135) { $right++ }
                $tile = $image.GetPixel([int]($w*.5+($x-45)*$unit),[int]($h*.5+($y+53)*$unit))
                $deck += [int]$tile.R - [int]$tile.G
            }
        }
        # Signed red-green difference distinguishes the blue deck from purple, independent of window fade.
        return [pscustomobject]@{frame=$Name; gem=$gem; center=$center; right=$right; deck=$deck}
    } finally { $image.Dispose() }
}
function Verify-Pixels {
    $samples = @{}
    foreach ($name in 'spawn','moved','collected','night','retained','reset','offline') {
        $samples[$name] = Sample-Game $name
    }
    $samples.Values | Sort-Object frame | ConvertTo-Json | Set-Content "$out/pixels.json"
    if ($samples.spawn.center -lt 40 -or $samples.moved.center -gt 10 -or
        $samples.spawn.right -gt 10 -or $samples.moved.right -lt 40) { throw 'Robot did not move on screen' }
    foreach ($name in 'spawn','moved','reset','offline') {
        if ($samples[$name].gem -lt 30) { throw "Missing target in $name" }
    }
    foreach ($name in 'collected','night','retained') {
        if ($samples[$name].gem -gt 5 -or $samples[$name].right -lt 40) { throw "Lost collection state in $name" }
    }
    if ($samples.collected.deck -ge 0 -or $samples.night.deck -le 0 -or
        $samples.night.deck -ne $samples.retained.deck -or
        $samples.offline.deck -le 0) { throw 'Gameplay scene switch or recovery failed' }
}
try {
    $appPid = $report.processId
    if ($report.bundledSceneSha256 -ne (Get-FileHash $baseScene).Hash -or $report.bundledTriangles -ne $mainCount) {
        throw 'Initial game scene mismatch'
    }
    $size = $report.frames | Select-String 'size=(\d+)x(\d+)$' | Select-Object -Last 1
    $w = [int]$size.Matches[0].Groups[1].Value
    $h = [int]$size.Matches[0].Groups[2].Value
    $unit = [Math]::Min($w,$h)/420
    Device shell mkdir -p $remote
    foreach ($file in Get-ChildItem "$feed" -File | Where-Object Extension -In '.becat','.bechunk') {
        Device push $file.FullName "$remote/$($file.Name)"
    }
    Activate 1 "BE4 active v1 triangles=$mainCount .* group=main layers=2"
    Wait-Log 'Wang game v1 .*buttons=0 x=0\.0 z=0\.0 score=0 targets=3 hidden=false'
    Capture spawn
    Invoke-TestInput swipe ([int]($w*.10)) ([int]($h*.7)) ([int]($w*.38)) ([int]($h*.7)) 1150
    Wait-Log 'Wang game v1 .*buttons=0 x=3\.1 z=0\.0 score=0 targets=3 hidden=false'
    Capture moved
    Invoke-TestInput tap ([int]($w*.83)) ([int]($h*.6))
    Wait-Log 'Wang game v1 .*buttons=64 x=3\.1 z=0\.0 score=1 targets=3 hidden=true'
    Wait-Log 'Wang game v1 .*buttons=0 x=3\.1 z=0\.0 score=1 targets=3 hidden=true'
    Start-Sleep -Milliseconds 200
    Capture collected
    Wait-Log ("BEP1 package=" + [regex]::Escape($package) + " cache=.*/no_backup/BEP1")
    Activate 90 'BE4 rejected update: SecurityException: invalid signature v90'
    Activate 91 'BE4 rejected update: SecurityException: invalid signature v91'
    Activate 2 "BE4 active v2 triangles=$nightCount .* group=night layers=2"
    Wait-Log 'Wang game v2 .*buttons=0 x=3\.1 z=0\.0 score=1 targets=3 hidden=true'
    Start-Sleep -Milliseconds 200
    Capture night
    Activate 3 'BE4 rejected update: IllegalArgumentException: actor binding'
    Activate 4 'BE4 rejected update: IllegalArgumentException: material code'
    Activate 5 'BE4 rejected update: IllegalArgumentException: inconsistent triangle binding'
    Capture retained
    $cx = [int]($w-130*$unit)
    $cy = [int]($h-43*$unit)
    Invoke-TestInput swipe $cx $cy $cx $cy 450
    Wait-Log 'Wang game v2 .*buttons=32 x=3\.1 z=0\.0 score=1 targets=3 hidden=true camera=-?0\.0*[1-9]'
    Capture orbit
    Invoke-TestInput tap ([int]($w-40*$unit)) ([int](35*$unit))
    Wait-Log 'Wang game v2 .*buttons=128 x=0\.0 z=0\.0 score=0 targets=3 hidden=false camera=0\.0'
    Start-Sleep -Milliseconds 200
    Capture reset
    if ((Device shell pidof $package) -ne $appPid) { throw 'Player unexpectedly restarted' }
    $lines = Device logcat -d "--pid=$appPid" -s 'BlackEngine:I'
    $lines | Set-Content "$out/live.log" -Encoding utf8NoBOM
    if ($lines -match 'BE4 active v(?:[345]|90|91)') { throw 'Invalid actor scene became active' }
    Device shell mv $remote "$remote.offline"
    Restart-TestPlayer
    Wait-Log 'BE4 restored v2'
    Wait-Log 'BE4 rejected update: FileNotFoundException'
    Wait-Log "BE4 active v2 triangles=$nightCount .* group=night layers=2"
    Wait-Log 'Wang game v2 .*buttons=0 x=0\.0 z=0\.0 score=0 targets=3 hidden=false'
    Wait-Log 'frames=120 avgCpuUs='
    Capture offline
    Verify-Pixels
    Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Set-Content "$out/offline.log" -Encoding utf8NoBOM
    "Android project verified: triangles $mainCount -> $nightCount; touch move/pickup, retained v2, rejected v3-5, orbit, reset, cold v2"
} finally {
    Device uninstall $package
}
