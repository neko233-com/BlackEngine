#requires -Version 7.7
param([string]$Engine="$PSScriptRoot/../..",[string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$out=[IO.Directory]::CreateDirectory("$root/build/settings-$([guid]::NewGuid().ToString('N'))").FullName
$project="$out/星海 2D"
$previous=$env:LOCALAPPDATA
$env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/local").FullName
Push-Location -LiteralPath $root
try {
    pwsh -NoProfile -File "$Engine/tools/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $project
    if ($LASTEXITCODE) {throw 'Create failed'}
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    $files=@("$project/game.settings.json","$project/player.settings.json","$project/assets/main.scene")
    $before=(Get-FileHash -LiteralPath $files).Hash -join ':'
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Settings.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$out/bin/BlackEngine-Editor.exe" $project $Engine $out | Tee-Object "$out/session.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/session.log" -SimpleMatch 'Settings PASS')) {throw "Settings probe failed in $out"}
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/SettingsWorkspace.wang' -OutDir "$out/workspace" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/workspace/fonts"
    & "$out/workspace/BlackEngine-Editor.exe" $project $Engine $out | Tee-Object "$out/workspace.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/workspace.log" -SimpleMatch 'Settings workspace PASS')) {throw "Settings workspace probe failed in $out"}
    if ($before -ne ((Get-FileHash -LiteralPath $files).Hash -join ':') -or (Test-Path "$project/build")) {throw 'Unexpected project write or build'}
    Add-Type -AssemblyName System.Drawing
    foreach($frame in Get-ChildItem -LiteralPath $out -Filter '*.bmp'){
        $bmp=[Drawing.Bitmap]::new($frame.FullName)
        try {$bmp.Save("$out/$($frame.BaseName).png",[Drawing.Imaging.ImageFormat]::Png)}
        finally {$bmp.Dispose()}
    }
    "Settings evidence $out"
} finally {$env:LOCALAPPDATA=$previous;Pop-Location}
