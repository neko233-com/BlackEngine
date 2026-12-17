#requires -Version 7.5
# Private native gameplay probe. Never install, reuse a project or write to a
# user's account/cache. CaptureOnly produces evidence, not a verification pass.
param(
    [ValidateRange(0,131071)][int]$Start=0,
    [ValidateRange(1,131072)][int]$Count=131072,
    [ValidateSet('d3d12','wgl')][string]$GraphicsBackend='d3d12',
    [switch]$CaptureOnly
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if ($Start+$Count -gt 131072) { throw 'Replay range must fit within [0,131072)' }
if (!$IsWindows) { throw 'Replay matrix requires a Windows hardware graphics device' }
$GraphicsBackend=$GraphicsBackend.ToLowerInvariant()
$root=(Get-Item -LiteralPath "$PSScriptRoot/../..").FullName
. "$root/tools/wang.ps1"
. "$PSScriptRoot/renderer-probe.ps1"
$run=[IO.Directory]::CreateDirectory("$root/build/preview/$([guid]::NewGuid().ToString('N'))").FullName
Write-Host "Replay evidence=$run"
$project="$run/demo3d"
$previousWang=$env:WANG_EXE
try {
    if (!$env:WANG_EXE) { $env:WANG_EXE=(Get-Item -LiteralPath "$root/../wang/target/release/wang.exe").FullName }
    $compilerHash=(Get-FileHash -LiteralPath (Get-Wang)).Hash
    $meta=& "$root/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project | ConvertFrom-Json
    $identity=& "$root/tools/player-identity.ps1" -Project $project -RequireGraph
    $settings=& "$root/tools/read-game-settings.ps1" -Project $project
    if ($meta.template -cne 'demo3d' -or $meta.gameplay -cne 'src/gameplay.wang' -or
        $settings.speed -ne 1 -or $settings.palette -ne 0) { throw 'Unexpected replay fixture' }
    $plan=(& "$root/tools/project-graph.ps1" -Project $project).Selected
    $temp=[IO.Directory]::CreateTempSubdirectory('be-replay-matrix-')
    try {
        $stage=$temp.FullName
        Copy-Item -LiteralPath "$root/wang.toml","$root/src" -Destination $stage -Recurse
        $entry="$stage/src/windows_player.wang"
        $asset=@{BaseScene="$stage/base.bemesh";BaseTexture="$stage/base.betex";BaseAudio="$stage/base.beaudio";IconDir="$stage/icons"}
        & "$root/tools/stage-game.ps1" -Project $project -Stage $stage -Entry $entry -Speed $settings.speed *> "$run/build.log"
        & "$root/tools/icon.ps1" -Svg "$project/assets/icon.svg" -OutDir $asset.IconDir *>> "$run/build.log"
        & "$root/tools/cook-audio.ps1" -Audio $plan.audio -OutFile $asset.BaseAudio *>> "$run/build.log"
        & "$root/tools/cook-texture.ps1" -Texture $plan.texture -OutFile $asset.BaseTexture *>> "$run/build.log"
        & "$root/tools/cook-scene.ps1" -Scene $plan.scene -Tint $plan.rgb -OutFile $asset.BaseScene *>> "$run/build.log"
        & "$PSScriptRoot/build.ps1" -Game -Project $project -Identity $identity -Entry $entry -PreviewOnly -OutDir "$run/native" `
            -MatrixStart $Start -MatrixCount $Count -Width 320 -Height 240 -GraphicsBackend $GraphicsBackend @asset *>> "$run/build.log"
        if ($LASTEXITCODE -or $compilerHash -cne (Get-FileHash -LiteralPath (Get-Wang)).Hash) {
            throw "Replay build failed or compiler changed: $run/build.log"
        }
    } finally { $temp.Delete($true) }
} finally { $env:WANG_EXE=$previousWang }

$exe=(Get-Item -LiteralPath "$run/native/Matrix.exe").FullName
$launch=[Diagnostics.ProcessStartInfo]::new($exe,'--verify')
$launch.WorkingDirectory=$run
$launch.Environment['LOCALAPPDATA']=[IO.Directory]::CreateDirectory("$run/cache").FullName
$launch.UseShellExecute=$false
$launch.CreateNoWindow=$true
$launch.RedirectStandardOutput=$true
$launch.RedirectStandardError=$true
$path="$run/frames.bin"
$expected=96L*$Count
$timeoutMs=60000+50*$Count
$timer=[Diagnostics.Stopwatch]::StartNew()
$proc=[Diagnostics.Process]::Start($launch)
try {
    $processId=$proc.Id
    $trace=$proc.StandardError.ReadToEndAsync()
    $pipe=$proc.StandardOutput.BaseStream
    $block=[byte[]]::new(65536)
    $file=[IO.File]::Open("$path.partial",'CreateNew','Write','None')
    try {
        while ($true) {
            $remaining=$timeoutMs-$timer.ElapsedMilliseconds
            if ($remaining -le 0) { throw "Replay process exceeded $timeoutMs ms" }
            # Read the pipe as bytes, never through the PowerShell text pipeline.
            $read=$pipe.ReadAsync($block,0,$block.Length)
            if (!$read.Wait([int][Math]::Min(60000L,$remaining))) { throw 'Replay stdout stalled' }
            $n=$read.GetAwaiter().GetResult()
            if (!$n) { break }
            if ($file.Position+$n -gt $expected) { throw "Unexpected replay data past $expected bytes" }
            $file.Write($block,0,$n)
        }
        if (!$proc.WaitForExit(10000)) { throw 'Replay process failed to exit after EOF' }
        if ($proc.ExitCode -or $file.Position -ne $expected) {
            throw "Replay exit=$($proc.ExitCode) bytes=$($file.Position) expected=$expected; see $run/renderer.txt"
        }
    } finally { $file.Dispose() }
} finally {
    try {
        if (!$proc.HasExited) { $proc.Kill($true); $null=$proc.WaitForExit(10000) }
        if (!$trace.Wait(10000)) { throw 'Replay diagnostic pipe failed to close' }
        $log=$trace.GetAwaiter().GetResult()
        [IO.File]::WriteAllText("$run/renderer.txt",$log)
    } finally { $proc.Dispose() }
}
$timer.Stop()
$renderer=Get-PlayerRenderer -Log $log -GraphicsBackend $GraphicsBackend
[IO.File]::Move("$path.partial",$path)
$report=[ordered]@{
    format='be.replay-matrix/1';template=$meta.template;revision=$meta.revision;applicationId=$identity.applicationId
    start=$Start;count=$Count;recordBytes=96;bytes=$expected;sha256=(Get-FileHash -LiteralPath $path).Hash
    backend=$GraphicsBackend;renderer=$renderer.Adapter;width=320;height=240;pid=$processId
    durationMs=$timer.ElapsedMilliseconds;compilerSha256=$compilerHash;exeSha256=(Get-FileHash -LiteralPath $exe).Hash
}
$report | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$run/capture.json" -Encoding utf8NoBOM
if ($CaptureOnly) {
    Write-Host "Capture only (not verified): $path start=$Start count=$Count bytes=$expected"
    return
}
$result=@(& "$PSScriptRoot/check-replay-matrix.ps1" -Path $path -Start $Start -Count $Count)
if ($result.Count -ne 1 -or $result[0].distinctKeys -ne $Count) { throw 'Expected one complete replay verification summary' }
$report.summary=$result[0]
$report.passed=$true
$report | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath "$run/report.json" -Encoding utf8NoBOM
Write-Host "Replay verified: $run/report.json"
[pscustomobject]$report
