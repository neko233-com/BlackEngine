#requires -Version 7.5
using namespace System.Security.Cryptography
# A private native Player with an explicit disabled asset and no particle
# constructor. The only tampered files are copies in this test's profile.
param()
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/read-frame.ps1"
. "$PSScriptRoot/renderer-probe.ps1"
$tools=(Get-Item "$PSScriptRoot/..").FullName
$dir=[IO.Directory]::CreateDirectory("$tools/../build/preview/$([guid]::NewGuid().ToString('N'))").FullName
$project="$dir/game"
$id='org.example.stripped'
$exe="$dir/native/LivePlayer.exe"
$cache=[IO.Directory]::CreateDirectory("$dir/BlackEngine/Player").FullName
$active="$cache/active.bepack"
"Testing stripped game in $dir"
$null=& "$tools/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $project -ApplicationId $id
[ordered]@{
    format='blackengine.particles/1'; enabled=$false; canvas=$true; seed=233; count=48
    life=48; interval=24; x=0; y=1000; z=0; rgb='FFB84D'
} | ConvertTo-Json -Compress | Set-Content -LiteralPath "$project/assets/particles.json" -Encoding utf8NoBOM
& "$tools/player.ps1" windows -GraphicsBackend wgl -PreviewOnly -Project $project -OutDir "$dir/native" *> "$dir/build.log"
if (![IO.File]::Exists($exe)) { throw 'No native LivePlayer.exe' }
$key=[ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$dir/public.der",$key.ExportSubjectPublicKeyInfo())
    foreach ($v in 1,2) {
        $group=if ($v -eq 1) { 'main' } else { 'night' }
        & "$tools/publish-bundle.ps1" -Project $project -Signer $key -Version $v -OutDir "$dir/feed" -CookCache "$dir/cook"
        & "$tools/update-bundle.ps1" -ApplicationId $id -PublicKey "$dir/public.der" -SourceDir "$dir/feed" -Sprites -Bucket 0 -AssetGroup $group -Cache "$dir/$group"
        $bytes=[IO.File]::ReadAllBytes("$dir/$group/active.bepack")
        if ([Text.Encoding]::ASCII.GetString($bytes,0,4) -cne 'BEP4' -or [BitConverter]::ToInt32($bytes,4) -ne $v -or
            [BitConverter]::ToInt32($bytes,24) -ne 0 -or [BitConverter]::ToInt32($bytes,28) -ne 1) { throw "Expected disabled BEP4 $group" }
    }
} finally { $key.Dispose() }
[IO.File]::Copy("$dir/main/active.bepack",$active)
$night=[IO.File]::ReadAllBytes("$dir/night/active.bepack")
$start=[Diagnostics.ProcessStartInfo]::new($exe,'--verify')
$start.WorkingDirectory=$dir
$start.UseShellExecute=$false
$start.WindowStyle='Hidden'
$start.CreateNoWindow=$true
$start.Environment['LOCALAPPDATA']=$dir
$start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
$frameWidth,$frameHeight=960,540
$frame=[byte[]]::new($frameWidth*$frameHeight*4)
$game=$true
$metrics=[Collections.Generic.List[object]]::new()
$proc=[Diagnostics.Process]::Start($start)
$trace=$proc.StandardError.ReadToEndAsync()
try {
    $original=Read-Frame main 0 -Png
    # Every candidate uses the genuine night atlas and release 2. If even
    # one malformed candidate wins, its pixels or version floor will tell.
    $names='enabled','canvas','seed','count','life','interval','x','y','z','rgb'
    $lo=-1,0,0,0,0,0,-1000001,-1000001,-1000001,-1
    $hi=1,2,2147483647,4097,3601,3601,1000001,1000001,1000001,16777216
    $sha=[SHA256]::Create()
    try {
        for ($i=0; $i -lt $names.Length; ++$i) {
            foreach ($value in $lo[$i],$hi[$i]) {
                $bad=$night.Clone()
                [BitConverter]::GetBytes([int]$value).CopyTo($bad,24+4*$i)
                $n=$bad.Length-32
                $sha.ComputeHash($bad,0,$n).CopyTo($bad,$n)
                [IO.File]::WriteAllBytes("$active.tmp",$bad)
                [IO.File]::Move("$active.tmp",$active,$true)
                $tag="$($names[$i])=$value"
                if ((Read-Frame $tag) -cne $original) { throw "Invalid BEP4 activated: $tag" }
            }
        }
    } finally { $sha.Dispose() }
    [IO.File]::WriteAllBytes("$active.tmp",$night)
    [IO.File]::Move("$active.tmp",$active,$true)
    if ((Read-Frame night -Png) -ceq $original) { throw 'Valid v2 did not change GPU output' }
    $proc.StandardInput.Close()
    if (!$proc.WaitForExit(10000) -or $proc.ExitCode) { throw 'Native probe did not exit cleanly' }
} finally {
    if (!$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
    $playerLog=$trace.GetAwaiter().GetResult()
    $playerLog | Set-Content "$dir/renderer.txt"
    $proc.Dispose()
}
$renderer=Get-PlayerRenderer $playerLog wgl
$lines=$playerLog -split '\r?\n'
if (($lines -cmatch '^BE4 active=') -join ',' -cne 'BE4 active=1,BE4 active=2' -or
    'BE4 commits=2' -cnotin $lines -or ($lines -cmatch '^VFX ')) { throw 'Unexpected native commits or particle pass' }
$metrics | ConvertTo-Json -Depth 4 | Set-Content "$dir/frames.json"
"PASS stripped 2D $($renderer.Adapter): 20 invalid BEP4 overrides rejected; legal v2 applied, $($metrics.Count) readbacks; $dir"
