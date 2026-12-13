#requires -Version 7.5
param([switch]$BuildOnly)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
Push-Location -LiteralPath $root
try {
    if (!$BuildOnly) {
        & node -e "require.resolve('playwright-core',{paths:['./web']})"
        if ($LASTEXITCODE) { throw 'Set NODE_PATH to the directory containing playwright-core' }
    }
    $out=[IO.Directory]::CreateDirectory("$root/build/web/post-$([guid]::NewGuid().ToString('N'))").FullName
    Write-Host "WebGPU post evidence: $out"
    $volume=[ordered]@{
        format='be.post/1'; enabled=$true; brightness=13; contrast=272; saturation=181
        vignette_strength=144; vignette_radius=83; bloom_threshold=122; bloom_strength=117; tonemap=$true
    }
    $particles=[ordered]@{
        format='blackengine.particles/1'; enabled=$true; canvas=$true; seed=233
        count=48; life=48; interval=24; x=0; y=-230; z=0; rgb='FFB84D'
    }
    function Get-PackageHashes([string]$Dir) {
        Get-ChildItem -LiteralPath $Dir -File -Force -Recurse | Sort-Object FullName | ForEach-Object {
            "$($_.FullName) $((Get-FileHash -LiteralPath $_.FullName).Hash)"
        }
    }
    foreach ($id in 'demo2d','demo3d') {
        $folder=[IO.Directory]::CreateDirectory("$out/$id").FullName
        $project="$folder/game"
        $meta=& "$root/tools/templates.ps1" -Action Create -Id $id -ScenePreset gameplay -Project $project | ConvertFrom-Json
        $asset="$project/assets/post.json"
        if ($meta.template -cne $id -or $meta.gameplay -cne 'src/gameplay.wang' -or (Test-Path -LiteralPath $asset)) {
            throw "Expected a fresh $id gameplay project without post settings"
        }
        $particles | ConvertTo-Json | Set-Content -LiteralPath "$project/assets/particles.json" -Encoding utf8NoBOM
        foreach ($mode in 'missing','enabled','disabled') {
            $dir="$folder/$mode"
            if ($mode -ne 'missing') {
                $volume.enabled=$mode -eq 'enabled'
                $volume | ConvertTo-Json | Set-Content -LiteralPath $asset -Encoding utf8NoBOM
                Copy-Item -LiteralPath $asset -Destination "$folder/$mode.json"
            }
            if ($mode -eq 'disabled') {
                # Rebuilding over an enabled export must also remove its module.
                Copy-Item -LiteralPath "$folder/enabled" -Destination $dir -Recurse
            }
            Write-Host "Packaging WebGPU $id $mode"
            & "$root/tools/player.ps1" web -Project $project -OutDir $dir *> "$folder/$mode.log"
            if ($LASTEXITCODE -or !(Test-Path -LiteralPath "$dir/particles.mjs") -or
                (Test-Path -LiteralPath "$dir/post.mjs") -ne ($mode -eq 'enabled') -or
                [IO.File]::ReadAllText("$dir/index.html").Contains('data-post=') -ne ($mode -eq 'enabled')) {
                throw "Incorrect WebGPU post build: $folder/$mode.log"
            }
        }
        # Even disabled volumes must validate. Target a known good package;
        # rejection must not remove its shader, HTML or any other resource.
        $before=Get-PackageHashes "$folder/enabled"
        $invalid=Get-Content -LiteralPath "$folder/disabled.json" -Raw | ConvertFrom-Json
        $invalid.saturation=257
        $invalid | ConvertTo-Json | Set-Content -LiteralPath $asset -Encoding utf8NoBOM
        try {
            & "$root/tools/player.ps1" web -Project $project -OutDir "$folder/enabled" *> "$folder/rejected.log"
            throw 'Invalid volume was accepted'
        } catch {
            if ($_.Exception.Message -notlike '*Invalid assets/post.json: saturation out of range*') { throw }
            $_.Exception.Message | Add-Content -LiteralPath "$folder/rejected.log"
        } finally {
            Copy-Item -LiteralPath "$folder/disabled.json" -Destination $asset -Force
        }
        if (Compare-Object $before (Get-PackageHashes "$folder/enabled")) {
            throw "Rejected volume changed the previous export: $folder/enabled"
        }
        Write-Host "PASS $id rejected invalid post and preserved previous build"
    }
    if ($BuildOnly) { Write-Host "Run: node web/verify-post-volume.mjs `"$out`""; return }
    & node "$PSScriptRoot/verify-post-volume.mjs" $out
    if ($LASTEXITCODE) { throw "WebGPU post verification failed: $out" }
} finally { Pop-Location }
