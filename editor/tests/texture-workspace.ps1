#requires -Version 7.7
param([switch]$Build,[string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
$engine=(Get-Item "$PSScriptRoot/../..").FullName
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$old=$env:WANG_EXE
Push-Location "$PSScriptRoot/.."
try {
    $env:WANG_EXE=$Wang
    $out=[IO.Directory]::CreateDirectory("$pwd/build/texture-workspace-$([guid]::NewGuid().ToString('N'))").FullName
    $project="$out/星海 Studio"
    "Evidence: $out"
    pwsh -NoProfile -File "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    if ($LASTEXITCODE){throw 'Template creation failed'}
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    $art=[IO.Directory]::CreateDirectory("$project/assets/Art").FullName
    Copy-Item "$engine/assets/sprites.png" "$art/Atlas.png"
    Copy-Item "$engine/assets/sprites-night.png" "$art/Night.png"
    Copy-Item "$engine/assets/branding/default/app.ico" "$art/Badge.ico"
    Copy-Item "$engine/assets/branding/app.svg" "$art/Brand.svg"
    Copy-Item "$project/assets/preview.png" "$art/Preview.png"
    Copy-Item "$engine/assets/player.texture.json" "$art/Tile.texture.json"
    [IO.File]::WriteAllText("$art/Invalid.svg",'<svg width="12" height="12"><script/></svg>')
    $files=@("$art/Atlas.png","$art/Tile.texture.json","$art/Badge.ico","$project/assets/main.scene","$project/game.settings.json")
    $before=(Get-FileHash -LiteralPath $files).Hash -join ':'
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/TextureWorkspace.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    $mode=if($Build){'build'}else{'inspect'}
    & "$out/bin/BlackEngine-Editor.exe" $project $engine $out $mode | Tee-Object -FilePath "$out/session.log"
    if($LASTEXITCODE -or !(Select-String -LiteralPath "$out/session.log" -SimpleMatch 'Texture workspace PASS')){throw "Probe failed $LASTEXITCODE"}
    if($before -ne ((Get-FileHash -LiteralPath $files).Hash -join ':') -or (Test-Path "$art/Atlas.png.sprite.json")){throw 'Unexpected write'}
    Add-Type -AssemblyName System.Drawing
    foreach($file in Get-ChildItem -LiteralPath $out -Filter '*.bmp'){
        $bmp=[Drawing.Bitmap]::new($file.FullName)
        try {$bmp.Save("$out/$($file.BaseName).png",[Drawing.Imaging.ImageFormat]::Png)}
        finally {$bmp.Dispose()}
    }
} finally {$env:WANG_EXE=$old;Pop-Location}
