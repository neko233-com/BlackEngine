#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/rect-gpu-$([guid]::NewGuid().ToString('N'))").FullName
"Rectangle GPU: $out"
Push-Location -LiteralPath $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/RectGpu.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
} finally { Pop-Location }
# Indexed GLB with a real hole, not transparent pixels or a bounding box.
$null=[IO.Directory]::CreateDirectory("$out/assets/models")
$json='{"asset":{"version":"2.0"},"buffers":[{"byteLength":144}],"bufferViews":[{"buffer":0,"byteLength":96},{"buffer":0,"byteOffset":96,"byteLength":48}],"accessors":[{"bufferView":0,"componentType":5126,"count":8,"type":"VEC3","min":[-1.8,-1.8,0],"max":[1.8,1.8,0]},{"bufferView":1,"componentType":5123,"count":24,"type":"SCALAR"}],"meshes":[{"primitives":[{"attributes":{"POSITION":0},"indices":1}]}]}'
$json=$json.PadRight(($json.Length+3) -band -4,' ')
$writer=[IO.BinaryWriter]::new([IO.File]::Create("$out/assets/models/window.glb"))
try {
    foreach ($n in 0x46546c67,2,(28+$json.Length+144),$json.Length,0x4e4f534a) { $writer.Write([int]$n) }
    $writer.Write([Text.Encoding]::ASCII.GetBytes($json))
    $writer.Write(144);$writer.Write(0x004e4942)
    foreach ($s in 1.8,0.8) {
        foreach ($n in -1,-1,0,1,-1,0,1,1,0,-1,1,0) { $writer.Write([single]($s*$n)) }
    }
    foreach ($i in 0..3) {
        $j=($i+1)%4
        foreach ($n in $i,$j,($j+4),($j+4),($i+4),$i) { $writer.Write([uint16]$n) }
    }
} finally { $writer.Dispose() }
& "$out/bin/BlackEngine-Editor.exe" $out | Tee-Object "$out/probe.log"
if ($LASTEXITCODE) { throw "Rectangle GPU failed: $LASTEXITCODE" }
$lines=Get-Content -LiteralPath "$out/probe.log"
if ($lines[-1] -cnotmatch '^PASS WGL rectangle checks=(\d+)$') { throw 'Incomplete rectangle probe' }
$checks=[int]$Matches[1]
if ($lines[-2] -cnotmatch '^PASS WGL pierce checks=(\d+)$') { throw 'Incomplete pierce probe' }
$rays=[int]$Matches[1]
$pierce=@(foreach ($line in $lines) {
    if ($line -cmatch '^4K pierce ms=(\d+) hits=4096 layers=16$') { [int]$Matches[1] }
})
$renderer=@($lines | Where-Object { $_ -cmatch '^wang-gui OpenGL: .+' })
if ($renderer.Count -ne 1 -or $renderer[0] -match 'GDI Generic|llvmpipe|SwiftShader|software') { throw 'Missing WGL hardware' }
$times=@(foreach ($line in $lines) {
    if ($line -cmatch '^4K ms=(\d+) hits=100$') { [int]$Matches[1] }
})
if ($times.Count -ne 5 -or $checks -ne 52 -or $rays -ne 38 -or $pierce.Count -ne 2) { throw 'Missing GPU coverage' }
Add-Type -AssemblyName System.Drawing
$hashes=[ordered]@{}
foreach ($name in 'ortho-depth','persp-depth','ortho-glb','persp-glb','4k') {
    $image=[Drawing.Bitmap]::new("$out/$name.bmp")
    try {
        $width=$image.Width; $height=$image.Height
        if ($width -lt 3840 -or $height -lt 1800) { throw 'Expected a real 4K client' }
        $image.Save("$out/$name.png",[Drawing.Imaging.ImageFormat]::Png)
    } finally { $image.Dispose() }
    $hashes[$name]=(Get-FileHash -LiteralPath "$out/$name.bmp").Hash
}
if (@($hashes.Values | Sort-Object -Unique).Count -ne 5) { throw 'Identical 4K captures' }
$median=($times | Sort-Object)[2]
[ordered]@{renderer=$renderer[0].Substring(17);width=$width;height=$height;checks=$checks;ms=$times;medianMs=$median
    pierceChecks=$rays;overlap=4096;layers=16;orthoMs=$pierce[0];perspectiveMs=$pierce[1];sha256=$hashes} |
    ConvertTo-Json | Set-Content -LiteralPath "$out/summary.json"
"PASS WGL rectangle: $checks checks, 100 nodes, median $median ms. Pierce $rays checks and 4096 overlaps. $out"
