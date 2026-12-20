#requires -Version 7.7
# Exercise an actual maximized 4K window; no synthetic viewport fallback.
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/grid-$([guid]::NewGuid().ToString('N'))").FullName
"Grid probe: $out"
Push-Location $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Grid.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -LiteralPath "$root/../assets/gameplay.scene.json" -Destination "$out/sample.json"
    & "$out/bin/BlackEngine-Editor.exe" $out | Tee-Object "$out/grid.log"
    if ($LASTEXITCODE) { throw "Grid probe failed $LASTEXITCODE" }
    if (!(Select-String -LiteralPath "$out/grid.log" -Pattern '^PASS 4K Scene' -Quiet)) { throw 'Missing WGL proof' }
    Add-Type -AssemblyName System.Drawing
    $images='origin','wide','pan','positive','negative','near','orbit','deck'
    $hashes=foreach ($image in $images) {
        $bmp=[Drawing.Bitmap]::new("$out/$image.bmp")
        try {
            if ($bmp.Width -lt 3840 -or $bmp.Height -lt 1800) { throw 'Expected a real 4K client' }
            $bmp.Save("$out/$image.png",[Drawing.Imaging.ImageFormat]::Png)
        } finally { $bmp.Dispose() }
        (Get-FileHash -LiteralPath "$out/$image.png").Hash
    }
    if (($hashes|Sort-Object -Unique).Count -ne $images.Count) { throw 'Expected distinct grid and scene captures' }
    "Grid WGL readback PASS: $out"
} finally { Pop-Location }
