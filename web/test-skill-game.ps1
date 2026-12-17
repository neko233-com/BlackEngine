#requires -Version 7.5
# Build the opt-in skill project as a release player, never a reload preview.
param([switch]$AbiOnly)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
Push-Location -LiteralPath $root
try {
    if (!$AbiOnly) {
        & node -e "require.resolve('playwright-core',{paths:['./web']})"
        if ($LASTEXITCODE) { throw 'Set NODE_PATH to the directory containing playwright-core' }
    }
    $out=[IO.Directory]::CreateDirectory("$root/build/web/skill-$([guid]::NewGuid().ToString('N'))").FullName
    "Skill game build and evidence: $out"
    & "$root/tools/new-skill-game.ps1" -Project "$out/project"
    & "$root/tools/player.ps1" web -Project "$out/project" -OutDir "$out/player" *> "$out/build.log"
    if ($LASTEXITCODE -or !(Test-Path -LiteralPath "$out/player/index.html")) {
        throw "Skill game Web build failed: $out/build.log"
    }
    $options=@(if ($AbiOnly) { '--abi-only' })
    & node "$PSScriptRoot/verify-skill-game.mjs" $out @options
    if ($LASTEXITCODE) { throw "Skill game Web verification failed: $out" }
} finally { Pop-Location }
