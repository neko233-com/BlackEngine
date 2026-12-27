#requires -Version 7.5
# Build both formats offline; the reserved test endpoint is never contacted.
param([string]$Project="$PSScriptRoot/../../build/garden-v2",[string]$Bundletool)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/build-tooling/vulkan-package.ps1"
$root=(Get-Item "$PSScriptRoot/../..").FullName
. "$root/scripts/guard.ps1"
$null=Get-Wang
$toolchain=& "$PSScriptRoot/ensure-toolchain.ps1" -Action ensure -Root $root | ConvertFrom-Json -AsHashtable
$suffix=if ($IsWindows) {'.exe'} else {''}
$java=Join-Path $toolchain.jdkHome "bin/java$suffix"
$check="$PSScriptRoot/build-tooling/BundleCheck.java"
$player="$root/tools/player.ps1"
$pack="$root/tools/pack-apk.wang.ps1"
$dir=[IO.Directory]::CreateDirectory("$root/build/aab-export/$([guid]::NewGuid().ToString('N'))").FullName
"Output: $dir"
$apk="$dir/blackengine-game.apk"
$aab="$dir/blackengine-game.aab"
function Reject([scriptblock]$Action,$Pattern) {
    try { $null=& $Action } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw }
        return
    }
    throw "Expected rejection: $Pattern"
}
Reject { & $player web -AppBundle -OutDir $dir } 'requires android'
Reject { & $player android -AppBundle -VerifyInstall -OutDir $dir } 'split installation'
Reject { & $pack -AppBundle -MeasureFrames 1800 -OutDir $dir } 'probes'
Reject { & $pack -AppBundle -DevelopmentFeed -OutDir $dir } 'development feed'
Reject { & $pack -AppBundle -KeyAlias absent -OutDir $dir } 'Supply both'
Reject { & $pack -Bundletool "$dir/missing.jar" -OutDir $dir } 'requires -AppBundle'
if (Test-Path $apk) { throw 'A rejected request emitted an APK' }
& $player android -Project $Project -OutDir $dir *> "$dir/apk.log"
if (Test-Path $aab) { throw 'Default build unexpectedly emitted an AAB' }
$before=(Get-FileHash $apk).Hash
$zip=[IO.Compression.ZipFile]::OpenRead($apk)
try { Assert-VulkanPackage $zip } finally { $zip.Dispose() }
$ec=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try { $public=$ec.ExportSubjectPublicKeyInfo() } finally { $ec.Dispose() }
[IO.File]::WriteAllBytes("$dir/fixture.der",$public)
$url='https://updates.invalid/test'
& $player android -Project $Project -AppBundle -Bundletool $Bundletool -Bundle -PublicKey "$dir/fixture.der" -UpdateUrl $url -OutDir $dir *> "$dir/aab.log"
if ((Get-FileHash $apk).Hash -ne $before) { throw 'AAB export changed the APK' }
$digest=(Get-FileHash $aab).Hash
Reject { & $player android -Project $Project -AppBundle -Bundletool "$dir/missing.jar" -OutDir $dir } 'Missing bundletool'
if ((Get-FileHash $aab).Hash -ne $digest) { throw 'Failed export changed a valid AAB' }
$zip=[IO.Compression.ZipFile]::OpenRead($aab)
try {
    Assert-VulkanPackage $zip -Prefix 'base/'
    $reader=[IO.StreamReader]::new($zip.GetEntry('base/dex/classes.dex').Open(),[Text.Encoding]::ASCII)
    try { $dex=$reader.ReadToEnd() } finally { $reader.Dispose() }
    foreach ($text in $url,([Convert]::ToBase64String($public)), 'Lcom/blackengine/player/BundleStore;') {
        if (!$dex.Contains($text)) { throw 'Missing BE4 update configuration' }
    }
} finally { $zip.Dispose() }
& $java $check $aab inspect
if ($LASTEXITCODE) { throw 'Signed AAB failed inspection' }
foreach ($test in 'changed','added','removed','missing-asset') {
    $bad="$dir/$test.tmp"
    [IO.File]::Copy($aab,$bad)
    try {
        $z=[IO.Compression.ZipFile]::Open($bad,'Update')
        try {
            switch ($test) {
                changed {
                    $s=$z.GetEntry('base/assets/player.identity.json').Open()
                    try { $s.WriteByte(0) } finally { $s.Dispose() }
                    $reason='digest error'
                }
                added {
                    $z.CreateEntry('base/assets/extra').Open().Dispose()
                    $reason='Unsigned or multiple signers'
                }
                removed {
                    $z.GetEntry('base/lib/arm64-v8a/libblackengine.so').Delete()
                    $reason='Incomplete bundle'
                }
                missing-asset {
                    $z.GetEntry('base/assets/base.betex').Delete()
                    $reason='Missing signed entry'
                }
            }
        } finally { $z.Dispose() }
        $result=& $java $check $bad inspect 2>&1
        if (!$LASTEXITCODE -or !($result -match $reason)) { throw "Expected $test rejection: $result" }
        "Rejected: $test"
    } finally { [IO.File]::Delete($bad) }
}
"OK: default APK unchanged, signed AppBundle with BE4 configuration; 7 request and 4 artifact rejections"
