#requires -Version 7.5
param([Parameter(Mandatory)][string]$Scene,[string]$Tint)
$ErrorActionPreference='Stop'
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    throw 'D3D12 scene readback requires Windows x64'
}
. "$PSScriptRoot/../wang.ps1"
$wang=Get-Wang
$root=(Get-Item "$PSScriptRoot/../..").FullName
$dir=[IO.Directory]::CreateDirectory("$root/build/d3d12-scene-$([guid]::NewGuid().ToString('N'))").FullName
"Hardware scene readback only (no Player): $dir"
$mesh="$dir/scene.bemesh"
$cook=@{Scene=$Scene;OutFile=$mesh}
if ($Tint) { $cook.Tint=$Tint }
& "$PSScriptRoot/../cook-scene.ps1" @cook
try { Invoke-BeBuildBin -Wang $wang -Entry "$PSScriptRoot/Scene.wang" -OutDir $dir -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 600 }
catch { throw "D3D12 scene AOT build failed: $_" }
$exe="$dir/blackengine.exe"
$p=Start-Process -FilePath $exe -WorkingDirectory $dir -WindowStyle Hidden -PassThru -RedirectStandardOutput "$dir/stdout.log" -RedirectStandardError "$dir/stderr.log"
if (!$p.WaitForExit(30000)) { $p.Kill(); $p.WaitForExit(); throw "Scene timed out: $dir" }
if ($p.ExitCode) { throw "D3D12 readback failed ($($p.ExitCode)): $dir/stderr.log" }
$log=Get-Content "$dir/stdout.log" -Raw -Encoding utf8|ConvertFrom-StringData
if ($log.status -ne 'pass' -or !$log.adapter -or [int]$log.fence -ne 1 -or !$log.ContainsKey('flags') -or
    ([int]$log.flags -band 3) -or [int]$log.triangles -lt 1 -or 4*[int]$log.words -ne (Get-Item $mesh).Length) {
    throw "Invalid hardware readback: $dir"
}
$png="$dir/scene.png"
$img=[Drawing.Bitmap]::new($png)
try {
    if ($img.Width -ne 240 -or $img.Height -ne 180) { throw 'Bad readback dimensions' }
    $pixels=0
    for ($y=0;$y -lt $img.Height;$y++) {
        for ($x=0;$x -lt $img.Width;$x++) {
            if ($img.GetPixel($x,$y).ToArgb() -band 0xffffff) { $pixels++ }
        }
    }
    if (!$pixels -or $pixels -ne [int]$log.nonblack) { throw 'Readback pixel count mismatch' }
} finally { $img.Dispose() }
[ordered]@{
    format='be.windows-scene-readback/1';backend='d3d12';adapter=$log.adapter;fence=[int]$log.fence
    width=240;height=180;triangles=[int]$log.triangles;nonblack=$pixels
    meshSha256=(Get-FileHash $mesh).Hash;imageSha256=(Get-FileHash $png).Hash
    exeSha256=(Get-FileHash $exe).Hash;image=$png
}|ConvertTo-Json|Tee-Object -FilePath "$dir/report.json"
