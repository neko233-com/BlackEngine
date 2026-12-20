#requires -Version 7.5
# Render in isolated scratch space and retain just the latest frame pair and report.
param()
$ErrorActionPreference = 'Stop'
if (!$IsWindows) { throw 'This probe requires the Windows x64 Vulkan loader' }
. "$PSScriptRoot/../tools/wang.ps1"
$wang = Get-Wang
$root = Split-Path $PSScriptRoot
$entry = "$root/src/tools/NativeFrame.wang"
function Test-NativeFrame([string]$out) {
    Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir "$out/native" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 600
    if ((Get-Content -Raw "$out/native/wang.pack.json" | ConvertFrom-Json).target -cne 'bin-aot') {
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
            $program = $mode -eq 'native' ? $exe : $wang
            $arguments = @()
            if ($mode -eq 'interpreter') { $arguments = @('run',$entry) }
            try {
                Invoke-BeProcess $program $arguments 300 -ErrorFile "$dir/stderr.txt" |
                    Set-Content -LiteralPath "$dir/stdout.txt" -Encoding utf8NoBOM
            } catch {
                Get-Content stdout.txt,stderr.txt -ErrorAction SilentlyContinue
                throw
            }
            if (!(Test-Path -LiteralPath 'frame.png')) {
                Get-Content stdout.txt,stderr.txt -ErrorAction SilentlyContinue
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
    foreach ($mode in 'native','interpreter') {
        foreach ($name in 'frame.png','stdout.txt','stderr.txt') {
            [IO.File]::Move("$out/$mode/$name","$evidence/$mode/$name",$true)
        }
    }
    [IO.File]::Move("$out/report.json","$evidence/report.json",$true)
    foreach ($field in 'stdout','stderr','png','colors') {
        if ($report.native[$field] -cne $report.interpreter[$field]) { throw "$field mismatch: $evidence" }
    }
    $report.native.stats
    "PASS: identical native/interpreter PNG and streams; colors=$($report.native.colors) report=$evidence/report.json"
}
$evidence = "$root/build/native-frame"
foreach ($path in "$root/build",$evidence,"$evidence/native","$evidence/interpreter") {
    if ([IO.Directory]::CreateDirectory($path).Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Linked frame output directory: $path"
    }
}
$lock = [IO.File]::Open("$evidence/.frame-lock",'OpenOrCreate','ReadWrite','None')
try {
    $run = New-BeRunCache
    try { Test-NativeFrame $run.FullName }
    finally { Close-BeRunCache $run }
} finally { $lock.Dispose() }
