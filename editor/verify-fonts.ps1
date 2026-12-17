#requires -Version 7.5
# Verify launch-time font selection using disposable copies. Do not edit installed assets or user preferences.
param([string]$App="$PSScriptRoot/dist",[string]$Engine="$PSScriptRoot/../BlackEngine")
$ErrorActionPreference='Stop'
$Engine=(Get-Item -LiteralPath $Engine).FullName
$App=(Get-Item -LiteralPath $App).FullName
$out=[IO.Directory]::CreateDirectory("$PSScriptRoot/build/faces-$([guid]::NewGuid().ToString('N'))").FullName
$demo="$out/Probe"
& "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $demo
if($LASTEXITCODE){throw 'Template failed'}
$old=$env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/profile").FullName
    $hash=@{}
    foreach($mode in 'sans','serif','missing-serif'){
        $dir=[IO.Directory]::CreateDirectory("$out/$mode").FullName
        [void][IO.Directory]::CreateDirectory("$dir/fonts")
        Copy-Item -LiteralPath "$App/BlackEngine-Editor.exe" -Destination $dir
        Copy-Item -LiteralPath "$App/fonts/NotoSansSC-Regular.ttf" -Destination "$dir/fonts"
        Copy-Item -Path "$App/fonts/OFL-*.txt" -Destination "$dir/fonts"
        if($mode -ne 'missing-serif'){
            Copy-Item -LiteralPath "$App/fonts/NotoSerifSC-Regular.ttf" -Destination "$dir/fonts"
        }
        $face=if($mode -eq 'sans'){'BlackEngine Sans'}else{'BlackEngine Serif'}
        [IO.File]::WriteAllLines("$env:LOCALAPPDATA/BlackEngine-Editor.ini",@('[Workspace]','Language=zh-CN',"Typeface=$face"))
        & "$dir/BlackEngine-Editor.exe" --project $demo --engine $Engine --smoke $dir | Out-Host
        if($LASTEXITCODE){throw "Launch failed: $mode"}
        $hash[$mode]=(Get-FileHash -LiteralPath "$dir/scene.bmp").Hash
    }
    if($hash.sans -eq $hash.serif -or $hash.sans -ne $hash['missing-serif']){throw 'Expected distinct Serif pixels and deterministic Sans fallback'}
    $hash | ConvertTo-Json | Set-Content -LiteralPath "$out/hashes.json"
    "Private fonts PASS: $out"
} finally {
    $env:LOCALAPPDATA=$old
}
