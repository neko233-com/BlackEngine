#requires -Version 7.5
# Disposable real Live session, with a visible game, no global input or installed changes.
param([switch]$Framework,[ValidateSet('wgl','d3d12')][string]$GraphicsBackend='wgl')
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$IsWindows) { throw 'Windows x64 required for this smoke test' }
$session=[guid]::NewGuid()
$root=Split-Path $PSScriptRoot
$base=[IO.Directory]::CreateDirectory("$root/build/code-test/$($session.ToString('N'))").FullName
"Watcher proof=$base"
$project="$base/星岛 Code"
$native=[IO.Path]::GetFullPath("$root/build/graph-preview/$($session.ToString('N'))/native")
if ($Framework) {
    $null=& "$PSScriptRoot/new-framework-game.ps1" -Template demo3d -Project $project
    # Edit a transitive import, not the package entry or any project src file.
    $vendor="$project/vendor/Framework233-BlackEngine"
    $source="$vendor/src/input.wang"
    $original=[IO.File]::ReadAllText($source)
    $swap='return keys + ((keys / a) % 2 - (keys / b) % 2) * (b - a);'
    $changed=$original.Replace($swap,'return keys;')
    $layout=$original.Replace('pub class Actions {','pub class Actions { revision: int64;')
    # The template validates the mask even on the zero-tick trial frame.
    $trial=$original.Replace($swap,'return -1;')
    $projectDigest=(& "$PSScriptRoot/reload-schema.ps1" -Source "$project/src" -DigestOnly).Digest
} else {
    $null=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    $source="$project/src/gameplay.wang"
    $original=[IO.File]::ReadAllText($source)
    $changed=$original.Replace('ticks * session.speed','ticks * session.speed * 2')
    $layout=$original.Replace('speed: int64;','speed: int32;')
    $trial=$original.Replace('Assert(count <= 15);','Assert(count <= 15); session.poses.Clear(); return;')
}
if ($original -cin @($changed,$layout,$trial)) { throw 'Unexpected source for watcher test' }
function Save-Game([string]$Body,[string]$FilePath=$source) {
    [IO.File]::WriteAllText("$FilePath.tmp",$Body)
    [IO.File]::Move("$FilePath.tmp",$FilePath,$true)
}
function Wait-Line([string]$Pattern) {
    $clock=[Diagnostics.Stopwatch]::StartNew()
    do {
        $lines=@(Receive-Job $worker -Keep -ErrorAction Stop)
        $matchesFound=@($lines -cmatch $Pattern)
        if ($matchesFound.Count) {
            $matchesFound[-1] | Write-Host
            return $matchesFound[-1]
        }
        if ($worker.State -notin 'Running','NotStarted') { break }
        Start-Sleep -Milliseconds 120
    } while ($clock.Elapsed.TotalSeconds -lt 120)
    throw "Missing $Pattern in $base/session.log"
}
function Check-Player([int]$Generation,[string]$Status="accepted:$Generation") {
    $game.Refresh()
    if ($game.HasExited) { throw "Player exited: $($game.ExitCode)" }
    if ($game.MainWindowHandle -ne $handle) { throw "Player window changed: $handle to $($game.MainWindowHandle) ($($game.MainWindowTitle))" }
    $modules=@($game.Modules | Where-Object ModuleName -CMatch '^game-[0-9]+\.dll$')
    if ($modules.Count -ne 1 -or $modules[0].FileName -ine "$native\game-$Generation.dll") { throw "Expected only module $Generation" }
    if ([IO.File]::ReadAllText("$native/code.status") -cne $Status) { throw "Missing $Status acknowledgement" }
    if ($Framework -and (& "$PSScriptRoot/reload-schema.ps1" -Source "$project/src" -DigestOnly).Digest -cne $projectDigest) {
        throw 'Framework test must never change project src'
    }
}
$worker=Start-ThreadJob -ArgumentList $PSScriptRoot,$project,$session,$GraphicsBackend -ScriptBlock {
    param($tools,$gameDir,$sessionId,$backend)
    $ErrorActionPreference='Stop'
    & "$tools/live-graph.ps1" -Project $gameDir -Session $sessionId -GraphicsBackend $backend -WatchCode -Launch 3>&1 | ForEach-Object { "$_" }
}
$game=$null
try {
    $line=Wait-Line '^code-watch pid=[0-9]+ '
    $game=Get-Process -Id ([int]$line.Split(' ')[1].Split('=')[1])
    if ($game.Path -ine "$native\LivePlayer.exe") { $game=$null; throw 'Wrong game path' }
    $null=$game.WaitForInputIdle(20000)
    $startup=[Diagnostics.Stopwatch]::StartNew()
    do {
        Start-Sleep -Milliseconds 80
        $game.Refresh()
        if ($game.HasExited) { throw "Player startup failed: $($game.ExitCode)" }
    } while ($game.MainWindowTitle -notlike '*WASD*' -and $startup.Elapsed.TotalSeconds -lt 20)
    $handle=$game.MainWindowHandle
    if (!$handle -or $game.MainWindowTitle -notlike '*WASD*') { throw "No playable window: $($game.MainWindowTitle)" }
    $exeHash=(Get-FileHash -LiteralPath $game.Path).Hash
    $initial=(Get-Content -LiteralPath "$native/source.json" -Raw | ConvertFrom-Json).digest
    if ($line -cnotmatch " digest=$initial$") { throw 'Startup digest does not match the player' }
    Save-Game $changed
    $start=Wait-Line '^code-start=1 digest=[0-9a-f]{64}$'
    $edited=$start.Split('=')[-1]
    if ($edited -ceq $initial) { throw 'Code save did not change the digest' }
    $file="$project/game.settings.json"
    $settings=Get-Content -Raw -LiteralPath $file|ConvertFrom-Json
    $settings.speed=2
    $settings|ConvertTo-Json|Set-Content "$file.tmp"
    [IO.File]::Move("$file.tmp",$file,$true)
    $null=Wait-Line '^committed=2 .* speed=2 group=main'
    $null=Wait-Line "^code-accepted=1 digest=$edited$"
    Check-Player 1
    if ($Framework) {
        # Invalid metadata must stop the scan before assigning a generation.
        $manifest="$vendor/wang.toml"
        $package=[IO.File]::ReadAllText($manifest)
        try {
            Save-Game ($package.Replace('version = "', 'version = "invalid-')) $manifest
            $null=Wait-Line '^Source scan failed: .*Framework233-BlackEngine'
            Check-Player 1
        } finally { Save-Game $package $manifest }
    }
    Save-Game ($original+[char]10+'fn broken( {}')
    $null=Wait-Line '^code-failed=2 '
    Check-Player 1
    Save-Game $layout
    $null=Wait-Line '^code-failed=3 .*schema'
    Check-Player 1
    # A bad trial output must not replace the working module.
    Save-Game $trial
    $null=Wait-Line '^code-rejected=4 '
    Check-Player 1 'rejected:4'
    Save-Game $original
    $null=Wait-Line "^code-accepted=5 digest=$initial$"
    Check-Player 5
    if ((Get-FileHash -LiteralPath $game.Path).Hash -cne $exeHash) { throw 'Player executable changed' }
    if ([IO.File]::Exists("$native/game-1.dll") -or [IO.File]::Exists("$native/game-4.dll")) { throw 'Retired DLL was not reclaimed' }
    if (!$game.CloseMainWindow() -or !$game.WaitForExit(15000) -or $game.ExitCode) { throw 'Player exit failed' }
    $null=Wait-Job $worker -Timeout 15
    if ($worker.State -ne 'Completed') { throw 'Watcher did not exit when the window closed' }
    [ordered]@{
        framework=[bool]$Framework; backend=$GraphicsBackend; pid=$game.Id; hwnd=$handle.ToInt64()
        source=[IO.Path]::GetRelativePath($project,$source); exeSha256=$exeHash
        initial=$initial; edited=$edited; accepted=@(1,5); buildFailures=@(2,3); rejected=4
    } | ConvertTo-Json | Set-Content -LiteralPath "$base/summary.json"
    "PASS watcher PID=$($game.Id) HWND=$handle; v1, settings, syntax, layout, trial refusal, v5 and shutdown; framework=$Framework backend=$GraphicsBackend"
} finally {
    if ($game) {
        if (!$game.HasExited) { $null=$game.CloseMainWindow() }
        $game.Dispose()
    }
    Stop-Job $worker
    Receive-Job $worker -ErrorAction Continue *> "$base/session.log"
    Remove-Job $worker
}
