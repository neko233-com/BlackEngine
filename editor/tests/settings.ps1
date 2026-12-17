#requires -Version 7.5
param([string]$Engine="$PSScriptRoot/../../BlackEngine",[string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
if (!$Wang) { $Wang="$root/../wang/target/release/wang.exe" }
$Wang=(Get-Item -LiteralPath $Wang).FullName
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
    & $Wang build-bin tests/settings.wang --backend native --no-plugins -o "$out/bin"
    if ($LASTEXITCODE) {throw 'Native probe build failed'}
    Copy-Item -Recurse ../wang-gui/fonts/private "$out/bin/fonts"
    & "$out/bin/BlackEngine-Editor.exe" $project $Engine $out | Tee-Object "$out/session.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/session.log" -SimpleMatch 'Settings PASS')) {throw "Settings probe failed in $out"}
    & $Wang build-bin tests/settings-workspace.wang --backend native --no-plugins -o "$out/workspace"
    if ($LASTEXITCODE) {throw 'Workspace settings probe build failed'}
    Copy-Item -Recurse ../wang-gui/fonts/private "$out/workspace/fonts"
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
