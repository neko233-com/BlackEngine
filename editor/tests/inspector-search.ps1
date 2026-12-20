#requires -Version 7.7
param([string]$Engine="$PSScriptRoot/../..",[string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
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
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/InspectorSearch.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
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
