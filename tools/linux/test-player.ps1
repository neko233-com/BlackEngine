#requires -Version 7.7
# Real Linux inventory, cooked scene and Wang ABI2, without opening a window.
$ErrorActionPreference='Stop'
$root=(Get-Item "$PSScriptRoot/../..").FullName
. "$root/tools/wang.ps1"
$wang=Get-Wang
$run=New-BeRunCache
try {
    $project=Join-Path $run.FullName 'project'
    & "$root/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project | Out-Null
    $stage=Join-Path $run.FullName 'stage'
    [void][IO.Directory]::CreateDirectory($stage)
    Copy-Item -LiteralPath "$root/wang.toml" -Destination $stage
    Copy-Item -LiteralPath "$root/src" -Destination $stage -Recurse
    $payload=Join-Path $run.FullName 'payload'
    $entry=Join-Path $stage 'src/PlayerGeometry.wang'
    $receipt=& "$root/tools/build-wanglib.ps1" -Action Build -Platform linux -Source $project -PlayerEntry $entry -Out $payload | ConvertFrom-Json
    if (!$receipt.wbcComplete -or $receipt.platform -cne 'linux') { throw 'Linux gameplay WBC receipt is incomplete' }
    Invoke-BeProcess $wang @('check',$entry) 60 -SlotWaitSeconds 20 | ForEach-Object { Write-Verbose $_ }
    & "$root/tools/cook-texture.ps1" -Texture "$project/assets/warm.layers.json" -OutFile "$payload/default.betex" | Out-Null
    & "$root/tools/cook-scene.ps1" -Scene "$project/assets/main.scene" -OutFile "$payload/scene.bemesh" | Out-Null
    & "$PSScriptRoot/compile-shaders.ps1" -OutDir $payload | Out-Null
    $keyboard=& "$root/tools/keyboard-map.ps1"
    $config=@{format='be.linux-player/1';title='BlackEngine Linux Player probe';width=1920;height=1080;game=$true;keyboard=$keyboard}
    [IO.File]::WriteAllText("$payload/player.json",($config|ConvertTo-Json -Depth 8))
    $flags=@('--backend','native','--no-plugins')
    if ($IsLinux) {
        $embed=& "$PSScriptRoot/build-embed.ps1"
        $library=$embed.library
        $flags+=@('--target','x86_64-unknown-linux-gnu')
    } elseif ($IsMacOS) {
        $apple=& "$root/tools/apple/build-embed.ps1" -Action Status | ConvertFrom-Json
        if (!$apple.installed) { throw 'Build the verified Apple Wang Embed before the portable ABI test' }
        $library=($apple.targets | Where-Object triple -CEQ 'aarch64-apple-darwin').library -replace '\.a$','.dylib'
    } else { throw 'Linux Player headless test requires Linux x64 or macOS arm64' }
    $native=Invoke-BeBuildBin -Wang $wang -Entry "$PSScriptRoot/Player.wang" -OutDir $run.FullName -ExtraArgs $flags -TimeoutSeconds 180
    Push-Location -LiteralPath $payload
    try {
        Invoke-BeProcess $native.Exe @('--headless',$library) 60 -SlotWaitSeconds 20
        & "$PSScriptRoot/compile-shaders.ps1" -OutDir $payload -Presentation | Out-Null
        [IO.File]::WriteAllText("$payload/post.json",(@{format='be.post/1';enabled=$true;brightness=24;contrast=256;
            saturation=256;vignette_strength=0;vignette_radius=256;bloom_threshold=190;bloom_strength=0;
            tonemap=$false}|ConvertTo-Json -Compress))
        Invoke-BeProcess $native.Exe @('--headless',$library) 60 -SlotWaitSeconds 20
    }
    finally { Pop-Location }
} finally { Close-BeRunCache $run }
