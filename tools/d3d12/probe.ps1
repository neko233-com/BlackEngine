#requires -Version 7.5
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {throw 'D3D12 probe requires Windows x64'}
$root=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
. "$root/tools/wang.ps1"
if (!$Wang) { $Wang=Get-Wang }
$Wang=(Get-Item -LiteralPath $Wang).FullName
$out=[IO.Directory]::CreateDirectory("$root/build/d3d12-$([guid]::NewGuid().ToString('N'))").FullName
"Direct3D 12 evidence: $out"
$report=[ordered]@{format='be.d3d12/1';status='failed';backend='Direct3D 12';featureLevelRequested='12_0';timeoutMs=5000}
Push-Location $out
try {
    try { Invoke-BeBuildBin -Wang $Wang -Entry "$PSScriptRoot/Probe.wang" -OutDir $out -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 600 }
    catch { throw "D3D12 native compile failed: $_" }
    $p=Start-Process -FilePath "$out/blackengine.exe" -WorkingDirectory $out -WindowStyle Hidden -PassThru -RedirectStandardOutput "$out/stdout.log" -RedirectStandardError "$out/stderr.log"
    if (!$p.WaitForExit(30000)) { $p.Kill(); $p.WaitForExit();throw 'D3D12 process timed out' }
    if ($p.ExitCode) {throw "D3D12 probe exited $($p.ExitCode), see $out/stderr.log"}
    $log=@{}
    $fences=0
    foreach ($line in Get-Content -Encoding utf8 "$out/stdout.log") {
        $key,$value=$line.Split('=',2)
        if ($log.ContainsKey($key) -and $log[$key] -cne $value) {throw "Inconsistent D3D12 run: $key"}
        if ($key -eq 'fence') { $fences++ }
        $log[$key]=$value
    }
    if ($log.status -ne 'pass' -or !$log.adapter -or [int]$log.fence -ne 1 -or $fences -ne 3 -or
        $log.depth -ne 'D32_FLOAT' -or !$log.ContainsKey('flags') -or ([int]$log.flags -band 3)) {throw 'Invalid hardware result'}
    $report.adapter=$log.adapter
    foreach ($key in 'index','flags','vendor','device','fence','coverage') { $report[$key]=[int]$log[$key] }
    $bmp=[Drawing.Bitmap]::new("$out/triangle.png")
    try {
        if ($bmp.Width -ne 240 -or $bmp.Height -ne 180) {throw 'Unexpected size'}
        $report.width=$bmp.Width
        $report.height=$bmp.Height
        $report.rowPitch=1024
        $report.pixels=[ordered]@{}
        foreach ($pt in '4,4','50,145','120,36','190,145','120,114') {
            $x,$y=$pt.Split(',')
            $report.pixels[$pt]=$bmp.GetPixel([int]$x,[int]$y).ToArgb().ToString('X8').Substring(2)
        }
    } finally { $bmp.Dispose() }
    $report.pngSha256=(Get-FileHash "$out/triangle.png").Hash
    $report.completedSubmissions=$fences
    $report.depth=$log.depth
    $report.nearFirstSha256=(Get-FileHash "$out/near-first.png").Hash
    $report.farFirstSha256=(Get-FileHash "$out/far-first.png").Hash
    if ($report.nearFirstSha256 -ne $report.farFirstSha256) {throw 'Depth order changed visible pixels'}
    $report.status='pass'
} catch { $report.error=$_.Exception.Message;throw }
finally {
    Pop-Location
    $report|ConvertTo-Json -Depth 4|Tee-Object "$out/report.json"
}
