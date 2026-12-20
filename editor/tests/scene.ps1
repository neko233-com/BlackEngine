#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/scene-$([guid]::NewGuid().ToString('N'))").FullName
"Scene probe: $out"
Push-Location $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Scene.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    [void][IO.Directory]::CreateDirectory("$out/bin/fonts")
    foreach ($file in 'NotoSansSC-Regular.ttf','NotoSerifSC-Regular.ttf') {
        Copy-Item -LiteralPath "$guiRoot/fonts/private/$file" -Destination "$out/bin/fonts"
    }
    [void][IO.Directory]::CreateDirectory("$out/assets/models")
    foreach ($file in 'gameplay.scene.json','models/orbit.glb') {
        Copy-Item -LiteralPath "$root/../assets/$file" -Destination "$out/assets/$file"
    }
    & "$out/bin/BlackEngine-Editor.exe" $out | Tee-Object "$out/scene.log"
    if ($LASTEXITCODE) { throw "Scene probe failed $LASTEXITCODE" }
    Add-Type -AssemblyName System.Drawing
    foreach ($image in 'move','moving','cancelled','scale','rotate','orbit','flight','depth0','depth1') {
        $bmp=[Drawing.Bitmap]::new("$out/$image.bmp")
        try { $bmp.Save("$out/$image.png",[Drawing.Imaging.ImageFormat]::Png) }
        finally { $bmp.Dispose() }
    }
    $ref=(Get-FileHash "$out/move.png").Hash
    if ((Get-FileHash "$out/depth0.png").Hash -ne (Get-FileHash "$out/depth1.png").Hash -or
       (Get-FileHash "$out/flight.png").Hash -eq $ref -or
       (Get-FileHash "$out/cancelled.png").Hash -ne $ref -or
       (Get-FileHash "$out/moving.png").Hash -eq $ref -or
       (Get-FileHash "$out/orbit.png").Hash -eq $ref -or
       (Get-FileHash "$out/scale.png").Hash -eq $ref -or
       (Get-FileHash "$out/rotate.png").Hash -eq $ref) { throw 'Scene pixel regression' }
    "Scene WGL readback PASS: $out"
} finally { Pop-Location }
