#requires -Version 7.5
# A clean, unguarded comparison independent of any existing build/shots files.
param()
$ErrorActionPreference = 'Stop'
if (!$IsWindows) { throw 'This probe requires the Windows x64 Vulkan loader' }
. "$PSScriptRoot/../tools/wang.ps1"
$wang = Get-Wang
$root = Split-Path $PSScriptRoot
$entry = "$root/src/tools/native_frame.wang"
$out = [IO.Directory]::CreateDirectory("$root/build/native-frame/$([guid]::NewGuid().ToString('N'))").FullName
& $wang build-bin $entry --backend native --no-plugins -o "$out/native"
if ($LASTEXITCODE -or (Get-Content -Raw "$out/native/wang.pack.json" | ConvertFrom-Json).target -cne 'bin-aot') {
    throw 'Missing native AOT build'
}
$exe = "$out/native/blackengine.exe"
Add-Type -AssemblyName System.Drawing
$report = [ordered]@{ exe=(Get-FileHash $exe).Hash; compiler=(Get-FileHash $wang).Hash }
foreach ($mode in 'native','interpreter') {
    $dir = [IO.Directory]::CreateDirectory("$out/$mode").FullName
    Push-Location $dir
    try {
        if (Test-Path -LiteralPath 'frame.png') { throw 'Stale frame' }
        if ($mode -eq 'native') { & $exe >stdout.txt 2>stderr.txt }
        else { & $wang run $entry >stdout.txt 2>stderr.txt }
        if ($LASTEXITCODE -or !(Test-Path -LiteralPath 'frame.png')) {
            Get-Content stdout.txt,stderr.txt
            throw "$mode did not render: $dir"
        }
        $summary = Get-Content -Raw stdout.txt
        if ($summary -notmatch '(?m)^device=\S' -or $summary -notmatch 'urp full 160x96 .*scene=[1-9]') {
            throw "Missing device or geometry coverage: $summary"
        }
        $img = [Drawing.Bitmap]::new("$dir/frame.png")
        try {
            if ($img.Width -ne 160 -or $img.Height -ne 96) { throw 'Invalid frame size' }
            $colors = [Collections.Generic.HashSet[int]]::new()
            for ($y=0; $y -lt $img.Height; ++$y) {
                for ($x=0; $x -lt $img.Width; ++$x) { [void]$colors.Add($img.GetPixel($x,$y).ToArgb()) }
            }
            if ($colors.Count -lt 8) { throw 'Insufficient pixel variation' }
        } finally { $img.Dispose() }
        $report[$mode] = [ordered]@{
            stdout=(Get-FileHash stdout.txt).Hash
            stderr=(Get-FileHash stderr.txt).Hash
            png=(Get-FileHash frame.png).Hash
            colors=$colors.Count
            stats=$summary.Trim()
        }
    } finally { Pop-Location }
}
$report | ConvertTo-Json -Depth 4 | Set-Content "$out/report.json"
foreach ($field in 'stdout','stderr','png','colors') {
    if ($report.native[$field] -cne $report.interpreter[$field]) { throw "$field mismatch: $out" }
}
$report.native.stats
"PASS: identical native/interpreter PNG and streams; colors=$($report.native.colors) report=$out/report.json"
