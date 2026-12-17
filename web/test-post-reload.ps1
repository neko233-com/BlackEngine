#requires -Version 7.5
# Only builds a fresh private preview and candidate, never serves or updates a running game.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$id='post-test-'+[guid]::NewGuid().ToString('N').Substring(0,12)
$out=(New-Item -ItemType Directory -Path "$root/build/web/$id").FullName
$profileDir=Join-Path (Split-Path $out) "dev-$id"
$project=Join-Path $out 'reload'
"Post reload: $out"
$null=& "$root/tools/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $project
$asset="$project/assets/post.json"
$volume=[ordered]@{format='be.post/1';enabled=$true;tonemap=$true;brightness=12;contrast=300
    saturation=208;vignette_strength=112;vignette_radius=120;bloom_threshold=164;bloom_strength=96}
[IO.File]::WriteAllText($asset,($volume | ConvertTo-Json -Compress))
function Compile([int]$n) {
    & pwsh -NoProfile -File "$PSScriptRoot/build-reload.ps1" -Project $project -Profile $id -Generation $n *> "$out/gen-$n.log"
    $exit=$LASTEXITCODE
    Get-Content "$out/gen-$n.log" -Tail 4
    if ($n -lt 2) {
        if ($exit) { throw "Generation $n failed" }
    } elseif (!$exit -or [IO.Path]::Exists("$profileDir/game-$n.bewang") -or
        !(Select-String -LiteralPath "$out/gen-$n.log" -SimpleMatch 'Reload requires a new profile: post changed' -Quiet)) {
        throw "Expected post reload refusal: $n"
    }
}
Compile 0
$expected=Get-Content "$profileDir/source.json" -Raw | ConvertFrom-Json
if ($expected.post -cne (Get-FileHash -LiteralPath $asset).Hash -or ![IO.File]::Exists("$profileDir/site/post.mjs") -or
    ![IO.File]::ReadAllText("$profileDir/site/index.html").Contains(' data-post=')) { throw 'Initial profile post was not pinned' }
$movement="$project/src/main.wang"
$src=[IO.File]::ReadAllText($movement)
$pattern='dx * MOVE_SPEED * dt'
if (!$src.Contains($pattern)) { throw 'Unexpected template' }
[IO.File]::WriteAllText($movement,$src.Replace($pattern,$pattern+' * 2.0'))
Compile 1
$module=[IO.File]::ReadAllBytes("$profileDir/game-1.bewang")
$header=[Text.Encoding]::ASCII.GetString($module,32,512).Split([char]10)[0].Split(':')
if ($header[0] -cne 'BEW1' -or $header[1] -cne '1' -or $header[4] -ceq $expected.digest -or $header[3] -cne $expected.schema -or
    (Get-FileHash $asset).Hash -cne $expected.post) { throw 'G1 digest or schema mismatch' }
$volume.brightness=19
[IO.File]::WriteAllText($asset,($volume | ConvertTo-Json -Compress))
Compile 2
[IO.File]::Delete($asset)
Compile 3
"PASS post profile $id original and G1 code-only candidate ($($module.Length) bytes); edited and missing require new profile"
