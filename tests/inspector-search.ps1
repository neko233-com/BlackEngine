#requires -Version 7.5
param([string]$Engine="$PSScriptRoot/../../BlackEngine",[string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
if (!$Wang) { $Wang="$root/../wang/target/release/wang.exe" }
$Wang=(Get-Item -LiteralPath $Wang).FullName
$Engine=(Get-Item -LiteralPath $Engine).FullName
$out=[IO.Directory]::CreateDirectory("$root/build/inspector-search-$([guid]::NewGuid().ToString('N'))").FullName
$project="$out/星海 Studio"
$prev=$env:LOCALAPPDATA
Push-Location -LiteralPath $root
try {
    "Evidence: $out"
    pwsh -NoProfile -File "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    if ($LASTEXITCODE) {throw 'Create failed'}
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    $files=@("$project/game.settings.json","$project/player.settings.json","$project/assets/main.scene")
    $before=(Get-FileHash -LiteralPath $files).Hash -join ':'
    & $Wang build-bin tests/inspector-search.wang --backend native --no-plugins -o "$out/bin"
    if ($LASTEXITCODE) {throw 'Native probe build failed'}
    Copy-Item -Recurse ../wang-gui/fonts/private "$out/bin/fonts"
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/local").FullName
    & "$out/bin/BlackEngine-Editor.exe" $project $Engine $out | Tee-Object -FilePath "$out/session.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/session.log" -SimpleMatch 'Inspector search PASS')) {throw "Inspector probe failed $LASTEXITCODE"}
    if ($before -ne ((Get-FileHash -LiteralPath $files).Hash -join ':') -or (Test-Path "$project/build")) {throw 'Unexpected project write or build'}
    Add-Type -AssemblyName System.Drawing
    foreach ($frame in 'selected','transform','position','scale','material','empty') {
        $bmp=[Drawing.Bitmap]::new("$out/$frame.bmp")
        try {$bmp.Save("$out/$frame.png",[Drawing.Imaging.ImageFormat]::Png)}
        finally {$bmp.Dispose()}
    }
    "Inspector search evidence: $out"
} finally {$env:LOCALAPPDATA=$prev;Pop-Location}
