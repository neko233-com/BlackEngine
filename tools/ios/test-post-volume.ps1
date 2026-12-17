#requires -Version 7.5
# Local project exports only. Xcode source checks do not verify device pixels.
param([switch]$RequireXcode)
$ErrorActionPreference='Stop'
if ($RequireXcode -and !$IsMacOS) { throw 'Requires macOS + iPhoneOS SDK + Metal toolchain' }
$tools=Split-Path -Parent $PSScriptRoot
$run=[IO.Directory]::CreateDirectory("$tools/../build/ios-post/$([guid]::NewGuid().ToString('N'))").FullName
Write-Host "Evidence: $run"

function Test-SourcePackage($volume,[bool]$sprites,[bool]$particles) {
    $post=$null -ne $volume -and $volume.enabled
    $spec=Get-Content -LiteralPath project.yml -Raw
    $flags=@($spec -split '\r?\n' | Where-Object { $_ -cmatch '^\s*SWIFT_ACTIVE_COMPILATION_CONDITIONS:' })
    $expected=@()
    if ($particles) { $expected+='BE_PARTICLES' }
    if ($post) { $expected+='BE_POST' }
    if (Test-Path -LiteralPath Player/WebFallback.swift) { $expected+='BE_WEB_FALLBACK' }
    if ($flags.Count -ne [int][bool]$expected.Count -or
        ($expected.Count -and $flags[0].Trim() -cne ('SWIFT_ACTIVE_COMPILATION_CONDITIONS: "$(inherited) '+($expected -join ' ')+'"'))) {
        throw "Unexpected Swift feature flags: $flags"
    }
    if ((Test-Path -LiteralPath Player/Post.metal) -ne $post -or
        (Test-Path -LiteralPath Player/Post.swift) -ne $post -or
        (Test-Path -LiteralPath Player/Particle.metal) -ne $particles -or
        (Get-ChildItem Player -File -Recurse -Include 'post.json','*.html','*.js','*.wasm')) {
        throw "Unexpected iOS payload: $pwd"
    }
    $units=@(Get-ChildItem Player -File -Filter '*.cpp')
    if ($units.Count -ne 1) { throw 'Expected one Wang translation unit' }
    $source=Get-Content -LiteralPath $units[0].FullName -Raw
    if (!$source.Contains('#define BE_PROJECT_GAME 1') -or
        $source.Contains('#define BE_PROJECT_SPRITES 1') -ne $sprites -or
        $source.Contains('fn_m0__project_vfx_create(') -ne $particles) {
        throw 'Mismatched gameplay or particle ABI'
    }
    $files='Player.swift','Player.metal'
    if ($post) { $files+='Post.swift' }
    if ($particles) { $files+='Particle.metal' }
    foreach ($file in $files) {
        if ((Get-FileHash -LiteralPath "Player/$file").Hash -cne (Get-FileHash -LiteralPath "$PSScriptRoot/$file").Hash) {
            throw "Stale iOS source: $file"
        }
    }
    if ($post) {
        $shader=Get-Content -LiteralPath Player/Post.metal -Raw
        $math=& "$tools/windows/post-shader.ps1" -Backend effect -Volume $volume
        if (!$shader.Contains($math.Replace('applyVolume(int2','applyVolume(SceneTexture sourceColor, int2')) -or
            $shader.Contains('// POST_EFFECT') -or !$shader.Contains('postVertex(') -or !$shader.Contains('postFragment(')) {
            throw 'Missing shared grading function or Metal entry points'
        }
        foreach ($key in $volume.Keys) {
            if ($key -in 'format','enabled') { continue }
            $define='#define POST_'+$key.ToUpperInvariant()+' ('+[int]$volume[$key]+')'
            if (($shader -split '\r?\n') -cnotcontains $define) { throw "Missing Metal literal: $define" }
        }
    }
    if ($IsMacOS) { & "$PSScriptRoot/check-sources.ps1" -Particles:$particles -Post:$post | Out-Host }
}

$exports=foreach ($id in 'demo2d','demo3d') {
    $sprites=$id -eq 'demo2d'
    $project="$run/$id"
    $null=& "$tools/templates.ps1" -Action Create -Id $id -ScenePreset gameplay -Project $project
    $file="$project/assets/post.json"
    if ([IO.Path]::Exists($file) -or [IO.Path]::Exists("$project/assets/particles.json")) { throw 'Expected clean project' }
    foreach ($mode in 'missing','lite','enabled','disabled') {
        $dir="$run/$id-$mode"
        $zip="$dir/BlackEngine-iOS.zip"
        $particles=$mode -in 'enabled','disabled'
        if ($mode -eq 'enabled') {
            [ordered]@{format='blackengine.particles/1';enabled=$true;canvas=$sprites;seed=233;count=48
                life=48;interval=24;x=0;y=1000;z=0;rgb='FFB84D'} | ConvertTo-Json |
                Set-Content -LiteralPath "$project/assets/particles.json" -Encoding utf8NoBOM
        }
        $volume=$null
        if ($mode -ne 'missing') {
            $volume=[ordered]@{format='be.post/1';enabled=($mode -ne 'disabled');brightness=-12;contrast=290
                saturation=180;vignette_strength=32;vignette_radius=140;bloom_threshold=190;bloom_strength=48;tonemap=$true}
            if ($mode -eq 'lite') {
                $volume.bloom_strength=0
                $volume.tonemap=$false
                $volume.vignette_radius=256
            }
            $volume | ConvertTo-Json | Set-Content -LiteralPath $file -Encoding utf8NoBOM
            $digest=(Get-FileHash -LiteralPath $file).Hash
        }
        Write-Host "Exporting iOS $id $mode"
        $null=& "$tools/player.ps1" ios -Project $project -OutDir $dir
        if (($volume -and (Get-FileHash -LiteralPath $file).Hash -cne $digest) -or (!$volume -and [IO.Path]::Exists($file))) {
            throw 'Build changed the source volume'
        }
        [IO.Compression.ZipFile]::ExtractToDirectory($zip,"$dir/export")
        Push-Location -LiteralPath "$dir/export"
        try { Test-SourcePackage $volume $sprites $particles } finally { Pop-Location }
        [ordered]@{template=$id;mode=$mode;particles=$particles;volume=$volume;zip=$zip;sha256=(Get-FileHash -LiteralPath $zip).Hash}
    }

    $dest="$run/$id-enabled"
    $previous="$dest/BlackEngine-iOS.zip"
    $hash=(Get-FileHash -LiteralPath $previous).Hash
    try {
        & "$tools/pack-ios.ps1" -Game -Project $project -PostDigest '' -OutFile $previous
        throw 'Stale empty post digest accepted'
    } catch { if ($_.Exception.Message -notlike '*Post Processing changed during staging*') { throw } }
    $volume.saturation=257
    $volume | ConvertTo-Json | Set-Content -LiteralPath $file -Encoding utf8NoBOM
    try {
        & "$tools/player.ps1" ios -Project $project -OutDir $dest
        throw 'Invalid disabled volume accepted'
    } catch { if ($_.Exception.Message -notlike '*saturation out of range*') { throw } }
    finally { $volume.saturation=180; $volume | ConvertTo-Json | Set-Content -LiteralPath $file -Encoding utf8NoBOM }
    if ((Get-FileHash -LiteralPath $previous).Hash -cne $hash) { throw 'Failed builds changed a valid iOS export' }
}
if ($exports.Count -ne 8) { throw 'Incomplete iOS post matrix' }
[ordered]@{exports=$exports;rejectedInvalidDisabled=2;rejectedStaleDigest=2;previousExportsPreserved=$true
    appleTypecheckAndShaderCompile=$IsMacOS;signedBuild=$false;deviceVerified=$false;gpuReadback=$false} |
    ConvertTo-Json -Depth 5 | Tee-Object -FilePath "$run/report.json"
