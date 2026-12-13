#requires -Version 7.5
# A private instrumented native build, not the installed player. Only trusted
# GPU gameplay projects; no editor, current-user cache, network or global keys.
param(
    [string]$Project="$PSScriptRoot/../../build/garden-v2",
    [ValidateRange(1000,120000)][int]$Frames=1800,
    [ValidateRange(240,8192)][int]$Width=1920,
    [ValidateRange(240,8192)][int]$Height=1080,
    [ValidateSet('wgl','d3d12')][string]$GraphicsBackend='wgl',
    [ValidateRange(0.001,60000.0)][double]$P95BudgetMs=(1000.0/60.0)
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$IsWindows -or $Width*$Height -gt 16777216) { throw 'Requires Windows and at most 16 megapixels' }
$root=(Get-Item "$PSScriptRoot/../..").FullName
. "$root/tools/wang.ps1"
if (!$env:WANG_EXE) { $env:WANG_EXE=(Get-Item "$root/../wang/target/release/wang.exe").FullName }
$compilerHash=(Get-FileHash -LiteralPath (Get-Wang)).Hash
$Project=(Get-Item -LiteralPath $Project).FullName
$identity=& "$root/tools/player-identity.ps1" -Project $Project -RequireGraph
$meta=Get-Content "$Project/blackengine.project.json" -Raw | ConvertFrom-Json
$settings=& "$root/tools/read-game-settings.ps1" -Project $Project
if ($meta.template -cnotin 'demo2d','demo3d' -or $meta.gameplay -cne 'src/gameplay.wang' -or
    $settings.speed -ne 1 -or $settings.palette -ne 0) { throw 'Use an official gameplay project with speed=1 and palette=0' }
$sprites=$meta.template -ceq 'demo2d'
$run=[IO.Directory]::CreateDirectory("$root/build/preview/$([guid]::NewGuid().ToString('N'))").FullName
"Frame evidence=$run"
$plan=(& "$root/tools/project-graph.ps1" -Project $Project).Selected
$temp=[IO.Directory]::CreateTempSubdirectory('be-gpu-frames-')
$stage=$temp.FullName
try {
    Copy-Item -LiteralPath "$root/wang.toml","$root/src" -Destination $stage -Recurse
    $entry="$stage/src/windows_player.wang"
    & "$root/tools/stage-game.ps1" -Project $Project -Stage $stage -Entry $entry -Speed $settings.speed
    $asset=@{BaseScene="$stage/base.bemesh";BaseTexture="$stage/base.betex";BaseAudio="$stage/base.beaudio";IconDir="$stage/icons"}
    & "$root/tools/icon.ps1" -Svg "$Project/assets/icon.svg" -OutDir $asset.IconDir
    & "$root/tools/cook-audio.ps1" -Audio $plan.audio -OutFile $asset.BaseAudio
    & "$root/tools/cook-texture.ps1" -Texture $plan.texture -OutFile $asset.BaseTexture
    & "$root/tools/cook-scene.ps1" -Scene $plan.scene -Tint $plan.rgb -OutFile $asset.BaseScene
    & "$PSScriptRoot/build.ps1" -Game -Project $Project -Identity $identity -Entry $entry -PreviewOnly -OutDir "$run/native" -FrameCount $Frames -Sprites:$sprites -Width $Width -Height $Height -GraphicsBackend $GraphicsBackend @asset
    if ($LASTEXITCODE -or $compilerHash -ne (Get-FileHash -LiteralPath (Get-Wang)).Hash) { throw 'Native build failed or compiler changed' }
} finally { $temp.Delete($true) }

$exe="$run/native/FrameBudget.exe"
$start=[Diagnostics.ProcessStartInfo]::new($exe,'--verify')
$start.WorkingDirectory=$run
$start.Environment['LOCALAPPDATA']=$run
$start.CreateNoWindow=$true
$start.UseShellExecute=$false
$start.RedirectStandardOutput=$start.RedirectStandardError=$true
$proc=[Diagnostics.Process]::Start($start)
$trace=$proc.StandardError.ReadToEndAsync()
$size=$Width*$Height*4
$bytes=[byte[]]::new(2*$size+8*$Frames)
$stream=[IO.MemoryStream]::new($bytes,$true)
try {
    $pending=$proc.StandardOutput.BaseStream.CopyToAsync($stream)
    if (!$pending.Wait(30000+100*$Frames) -or !$proc.WaitForExit(10000)) { throw 'Frame probe timeout' }
    $log=$trace.GetAwaiter().GetResult()
    $log | Set-Content -LiteralPath "$run/renderer.txt"
    if ($proc.ExitCode -or $stream.Position -ne $bytes.Length) { throw "$GraphicsBackend budget capture failed ($($proc.ExitCode)): $log" }
    $processId=$proc.Id
} finally {
    if (!$proc.HasExited) { $proc.Kill();$proc.WaitForExit() }
    $stream.Dispose()
    $proc.Dispose()
}
. "$PSScriptRoot/renderer-probe.ps1"
$renderer=(Get-PlayerRenderer -Log $log -GraphicsBackend $GraphicsBackend).Adapter
$sync=if ($GraphicsBackend -eq 'd3d12') {'DXGI Present(0,0) and fence'} else {'glFinish and SwapBuffers'}
$info=@{}
foreach ($match in [regex]::Matches($log,'(?m)^FRAME ([^\r\n]+)')) {
    foreach ($field in $match.Groups[1].Value.Split(' ')) {
        $k,$v=$field.Split('=')
        $info.Add($k,$v)
    }
}
if ([int]$info.width -ne $Width -or [int]$info.height -ne $Height -or [int]$info.frames -ne $Frames -or
    [int]$info.warmup -ne 120 -or [int]$info.moves -lt 0.95*$Frames -or
    [int]$info.resets -ne [Math]::Ceiling($Frames/600) -or ($sprites -and [int]$info.maxBatch -lt 1) -or
    $info.stream -cnotmatch '\A[0-9a-f]{64}\z') { throw "Unexpected workload or static gameplay: $log" }

$png=$meta.template+'.png'
$hashes=foreach ($i in 0,1) {
    $bmp=[Drawing.Bitmap]::new($Width,$Height,[Drawing.Imaging.PixelFormat]::Format32bppRgb)
    try {
        $lock=$bmp.LockBits([Drawing.Rectangle]::new(0,0,$Width,$Height),'WriteOnly',$bmp.PixelFormat)
        try { [Runtime.InteropServices.Marshal]::Copy($bytes,$i*$size,$lock.Scan0,$size) }
        finally { $bmp.UnlockBits($lock) }
        $colors=[Collections.Generic.HashSet[int]]::new()
        for ($y=0;$y -lt $Height;$y+=8) {
            for ($x=0;$x -lt $Width;$x+=8) { [void]$colors.Add($bmp.GetPixel($x,$y).ToArgb()) }
        }
        if ($colors.Count -lt 8) { throw 'Empty hardware back buffer' }
        if ($i) {
            $bmp.RotateFlip([Drawing.RotateFlipType]::RotateNoneFlipY)
            $bmp.Save("$run/$png",[Drawing.Imaging.ImageFormat]::Png)
        }
        $sha=[Security.Cryptography.SHA256]::Create()
        try { [Convert]::ToHexString($sha.ComputeHash($bytes,$i*$size,$size)) } finally { $sha.Dispose() }
    } finally { $bmp.Dispose() }
}
if ($hashes[0] -eq $hashes[1]) { throw 'Consecutive post-run GPU frames are identical' }
$samples=[double[]]::new($Frames)
$misses=0
$total=0L
for ($i=0;$i -lt $Frames;$i++) {
    $ns=[BitConverter]::ToInt64($bytes,2*$size+8*$i)
    if ($ns -le 0) { throw 'Invalid steady-clock sample' }
    $samples[$i]=$ns/1000000.0
    $total+=$ns
    if ($samples[$i] -gt $P95BudgetMs) { ++$misses }
}
$sorted=$samples.Clone()
[Array]::Sort($sorted)
$median=$sorted[[int][math]::Ceiling($Frames*0.50)-1]
$p95=$sorted[[int][math]::Ceiling($Frames*0.95)-1]
$p99=$sorted[[int][math]::Ceiling($Frames*0.99)-1]
$memory=[long[]]@($info.privateStart,$info.privateMid,$info.privateEnd)
if ([long]$info.durationNs -lt $total -or [long]$info.durationNs -gt 1.1*$total -or
    ($memory | Where-Object { $_ -le 0 })) { throw 'Invalid measured interval or memory readings' }
$edge=if ($sprites) { 40 } else { 24 }
$report=[ordered]@{
    format='be.frame/1';platform='windows';template=$meta.template;applicationId=$identity.applicationId
    backend=$GraphicsBackend;renderer=$renderer;width=[int]$info.width;height=[int]$info.height
    frames=$Frames;warmup=120;durationMs=[long]$info.durationNs/1000000.0
    timing="Hidden $GraphicsBackend HWND: steady_clock from input through $sync, includes simulation, SHA-256 of poses/batches and submission. Two PNG validation readbacks excluded. Not scanout or GPU-only time."
    samplesMs=$samples;memoryKind='Process private committed bytes (GetProcessMemoryInfo PrivateUsage)';memoryBytes=$memory
    evidence=$png;processId=$processId;swapIntervalZeroRequested=([int]$info.swapZero -eq 1)
    workload="One fixed 60 Hz tick/frame; R then D/S/A/W, $edge frames per edge, every 600 frames"
    stateChanges=[int]$info.moves;resets=[int]$info.resets;maxSprites=[int]$info.maxBatch
    gameplaySha256=$info.stream;bgraSha256=$hashes;compilerSha256=$compilerHash;exeSha256=(Get-FileHash -LiteralPath $exe).Hash
    meanSimulationMs=[long]$info.simNs/1000000.0/$Frames;meanSpriteBatchMs=[long]$info.spritesNs/1000000.0/$Frames
    p50Ms=$median;p95Ms=$p95;p99Ms=$p99;targetP95Ms=$P95BudgetMs;overBudgetFrames=$misses;passed=($p95 -le $P95BudgetMs)
}
$report | ConvertTo-Json -Depth 4 -Compress | Set-Content -LiteralPath "$run/report.json" -Encoding utf8NoBOM
"Windows $($meta.template) $($Width)x$Height n=$Frames p50=$median p95=$p95 p99=$p99 over=$misses report=$run/report.json"
if (!$report.passed) { throw "$GraphicsBackend p95 exceeded $P95BudgetMs ms" }
