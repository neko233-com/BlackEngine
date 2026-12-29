#requires -Version 7.5
# Reference projects only. Keep each shared source tree byte-for-byte intact.
param([switch]$BuildOnly,[string]$UpgradeProject)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
Push-Location -LiteralPath $root
try {
    $out=[IO.Directory]::CreateDirectory("$root/build/web/identity-$([guid]::NewGuid().ToString('N'))").FullName
    "Identity fixtures: $out"
    foreach ($name in 'garden','islands') {
        $id=& "$root/tools/player-identity.ps1" -Project "$root/build/$name"
        if ($id.applicationId -cne "com.neko233.samples.$name" -or $id.version -ne '1.0.0' -or $id.build -ne 1) {
            throw "Use a clean $name 1.0.0 reference project"
        }
    }
    $copy=[IO.Directory]::CreateDirectory("$out/花园 Web").FullName
    foreach ($file in 'assets','src','blackengine.project.json','game.settings.json','player.settings.json','wang.toml') {
        Copy-Item -LiteralPath "$root/build/garden/$file" -Destination $copy -Recurse
    }
    # Escaping test in a private first build, not the delivered title.
    $game=Get-Content -LiteralPath "$copy/game.settings.json" -Raw | ConvertFrom-Json
    $game.title='花园 & "🌱" </title><b id="test">假标题</b>'
    $game | ConvertTo-Json | Set-Content -LiteralPath "$copy/game.settings.json" -Encoding utf8NoBOM
    & "$root/tools/player.ps1" web -Project $copy -OutDir "$out/first"
    if ($LASTEXITCODE) {throw 'Could not build garden v1'}
    Copy-Item -LiteralPath "$root/build/garden/game.settings.json" -Destination $copy -Force
    $settings=Get-Content -LiteralPath "$copy/player.settings.json" -Raw | ConvertFrom-Json
    $settings.version='1.0.1'
    $settings.build=2
    $settings | ConvertTo-Json | Set-Content -LiteralPath "$copy/player.settings.json" -Encoding utf8NoBOM
    & "$root/tools/player.ps1" web -Project "$root/build/islands"
    if ($LASTEXITCODE) {throw 'Could not build islands'}
    if (!$UpgradeProject) { $UpgradeProject=$copy }
    $id=& "$root/tools/player-identity.ps1" -Project $UpgradeProject
    if ($id.applicationId -cne 'com.neko233.samples.garden' -or $id.version -ne '1.0.1' -or $id.build -ne 2 -or $id.title -cne 'garden') {
        throw 'Expected garden 1.0.1 build 2 for the upgrade regression'
    }
    & "$root/tools/player.ps1" web -Project $UpgradeProject
    if ($LASTEXITCODE) {throw 'Could not build garden v2'}
    if (!$BuildOnly) {
        . "$root/tools/wang.ps1"
        $previous=$env:WANG_EXE
        try {
            $env:WANG_EXE=Get-Wang
            & node web/verify-identity.mjs $out
        } finally { $env:WANG_EXE=$previous }
        if ($LASTEXITCODE) {throw 'Identity isolation test failed'}
    }
} finally {Pop-Location}
