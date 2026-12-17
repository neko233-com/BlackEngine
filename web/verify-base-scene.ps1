#requires -Version 7.5
# Reuse a dedicated output folder both ways, and preserve a good build on bad input.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
Push-Location -LiteralPath $root
try {
    $work=[IO.Directory]::CreateDirectory("$root/build/web/base-$([guid]::NewGuid().ToString('N'))").FullName
    $base="$work/base.bemesh"
    $output="$work/app"
    $packer="$root/tools/pack-web.ps1"
    & "$root/tools/cook-scene.ps1" -Scene "$root/assets/behavior.scene.json" -OutFile $base
    & "$root/tools/cook-texture.ps1" -Texture "$root/assets/warm.layers.json" -OutFile "$work/detail.betex"
    & "$root/tools/cook-audio.ps1" -Audio "$root/assets/player.audio.json" -OutFile "$work/detail.beaudio"
    $assets=@{OutDir=$output;BaseTexture="$work/detail.betex";BaseAudio="$work/detail.beaudio"}
    function Fingerprint {
        (@(Get-ChildItem -File -LiteralPath $output | Sort-Object Name | ForEach-Object {
            "$($_.Name):$((Get-FileHash -LiteralPath $_.FullName).Hash)"
        }) -join ',')
    }
    function Reject([string]$Path,[string]$Reason) {
        $failure=''
        try { & $packer @assets -BaseScene $Path -Entry "$work/no-entry.wang" }
        catch { $failure=$_.Exception.Message }
        if ($failure -notmatch $Reason -or (Fingerprint) -cne $expected) {
            throw "Bad scene accepted, unexpected failure or last good build changed: $Path / $failure"
        }
        "Expected rejection: $([IO.Path]::GetFileName($Path))"
    }
    & $packer @assets
    if (!(Test-Path -LiteralPath "$output/wang_wasm.wasm")) { throw 'Missing primitive WASM' }
    & $packer @assets -BaseScene $base -Entry "$work/no-entry.wang"
    $expected=Fingerprint
    if ((Get-FileHash -LiteralPath "$output/base.bemesh").Hash -cne (Get-FileHash -LiteralPath $base).Hash) {
        throw 'Embedded BE2 bytes changed'
    }
    foreach ($unused in 'wang_wasm.wasm','bundle.json','wang.pack.json') {
        if (Test-Path -LiteralPath "$output/$unused") { throw "Stale $unused" }
    }
    Reject '' 'BaseScene requires'
    Reject 'relative.bemesh' 'BaseScene requires'
    Reject "$work/missing.bemesh" 'not exist|Cannot find|找不到|不存在'
    $bytes=[IO.File]::ReadAllBytes($base)
    [IO.File]::WriteAllBytes("$work/truncated.bemesh",$bytes[0..($bytes.Length-2)])
    Reject "$work/truncated.bemesh" 'Expected a regular BE2'
    [IO.File]::WriteAllBytes("$work/oversized.bemesh",[byte[]]::new(8650836+132))
    Reject "$work/oversized.bemesh" 'Expected a regular BE2'
    [BitConverter]::GetBytes([float]::NaN).CopyTo($bytes,480)
    [IO.File]::WriteAllBytes("$work/nan.bemesh",$bytes)
    Reject "$work/nan.bemesh" 'scene validation failed'
    & $packer @assets
    if (Test-Path -LiteralPath "$output/base.bemesh") { throw 'Stale base.bemesh' }
    if ((Get-Content -LiteralPath "$output/index.html" -Raw).Contains('data-base-scene')) { throw 'Stale digest marker' }
    & node web/verify-player.mjs $output
    if ($LASTEXITCODE) { throw 'Rebuilt primitive profile invalid' }
    "Web package PASS: primitive -> BE2 -> rejected replacements -> primitive / $work"
} finally { Pop-Location }
