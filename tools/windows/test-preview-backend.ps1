#requires -Version 7.5
# New projects only. No MSI install. -Launch briefly opens the actual windows.
param([switch]$Launch)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
$templates="$root/tools/templates.ps1"
$live="$root/tools/live-graph.ps1"
$check="$PSScriptRoot/check-profiles.ps1"
$run=[IO.Directory]::CreateDirectory("$root/build/windows/preview-graphics/$([guid]::NewGuid().ToString('N'))").FullName
$project="$run/双人 3D"
$game=[IO.Path]::GetFullPath("$project/build/player/Game.exe")
"Evidence=$run"
function Reject([scriptblock]$op,[string]$text) {
    try { & $op } catch {
        if (!$_.Exception.Message.Contains($text)) { throw }
        "Rejected: $text"
        return
    }
    throw "Expected refusal: $text"
}
function Assert-Build([string]$backend) {
    $actual=@(& $check -Project $project -GraphicsBackend $backend)
    if ($actual.Count -ne 1 -or $actual[0] -cne $app) { throw 'Profile check must return only applicationId' }
    $built="$project/build/native-windows"
    if ((Get-FileHash -LiteralPath $game).Hash -ne (Get-FileHash -LiteralPath "$built/BlackEnginePlayer.exe").Hash) {
        throw 'Stale Game.exe'
    }
    $link=(New-Object -ComObject WScript.Shell).CreateShortcut("$project/build/Play Game.lnk")
    if ($link.TargetPath -ne $game -or $link.Arguments -cne '--preview') { throw 'Stale preview shortcut' }
    Copy-Item -LiteralPath "$built/evidence/renderer.txt" -Destination "$run/$backend-renderer.txt"
}
function Assert-Launch([string]$kind,[string[]]$arguments,[string]$exe,[string]$profile) {
    $start=[Diagnostics.ProcessStartInfo]::new((Get-Command pwsh -CommandType Application | Select-Object -First 1).Source)
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.RedirectStandardOutput=$true
    $start.RedirectStandardError=$true
    foreach ($part in @('-NoProfile','-File')+$arguments) { $start.ArgumentList.Add($part) }
    $runner=[Diagnostics.Process]::Start($start)
    $stdout=$runner.StandardOutput.ReadToEndAsync()
    $stderr=$runner.StandardError.ReadToEndAsync()
    $deadline=[DateTime]::UtcNow.AddMinutes(3)
    $child=$null
    try {
        while (!$runner.HasExited -and [DateTime]::UtcNow -lt $deadline) {
            Start-Sleep -Milliseconds 250
            $name=[IO.Path]::GetFileNameWithoutExtension($exe)
            $child=Get-Process -Name $name -ErrorAction Ignore | Where-Object { $_.Path -eq $exe -and $_.Parent.Id -eq $runner.Id } | Select-Object -First 1
            if (!$child -or !$child.MainWindowHandle) { continue }
            $journal="$profile/BlackEngine/Games/$app/logs/player.log"
            if (!(Test-Path -LiteralPath $journal -PathType Leaf)) { continue }
            $text=Get-Content -LiteralPath $journal -Raw
            if ($text -notmatch "pid=$($child.Id) event=d3d12-present value=[1-9]") { continue }
            if (!$child.CloseMainWindow() -or !$child.WaitForExit(15000) -or $child.ExitCode) { throw "Could not close $kind" }
            if (!$runner.WaitForExit(15000) -or $runner.ExitCode) { throw "$kind bridge failed" }
            $output=$stdout.GetAwaiter().GetResult()
            if ($output -notmatch '(?m)^graphics=d3d12\r?$') { throw "Missing $kind routing evidence" }
            if ($kind -eq 'code-live' -and !$output.Contains("code-watch pid=$($child.Id) ")) { throw 'Missing code watcher' }
            Copy-Item -LiteralPath $journal -Destination "$run/$kind-journal.log"
            "$kind D3D12 present PID=$($child.Id)"
            return
        }
        throw "$kind exited early or did not present; see $run"
    } finally {
        if (!$runner.HasExited) { $runner.Kill($true); $runner.WaitForExit() }
        $stdout.GetAwaiter().GetResult() | Set-Content "$run/$kind.log"
        $stderr.GetAwaiter().GetResult() | Set-Content "$run/$kind-error.log"
        if ($child) { $child.Dispose() }
        $runner.Dispose()
    }
}
Reject { & $templates -Action List -GraphicsBackend d3d12 } 'GraphicsBackend requires'
Reject { & $live -Launch -GraphicsBackend d3d12 -Player 'unused' } 'GraphicsBackend requires'
& $templates -Action Create -Id demo3d -Project "$run/software" | Out-Null
Reject { & $templates -Action Build -Project "$run/software" -GraphicsBackend d3d12 } 'GraphicsBackend requires'
& $templates -Action Create -Id demo3d -ScenePreset gameplay -Project $project | Out-Null
$app=(& "$root/tools/player-identity.ps1" -Project $project).applicationId
& $templates -Action Build -Project $project -GraphicsBackend wgl *> "$run/wgl.log"
Assert-Build wgl
Reject { & $check -Project $project } 'backend mismatch'
& $templates -Action Verify -Project $project *> "$run/verify.log"
Assert-Build d3d12
$null=& $check -Project $project
Reject { & $check -Project $project -GraphicsBackend wgl } 'backend mismatch'
$marker="$project/build/player/Game.profiles"
$original=[IO.File]::ReadAllBytes($marker)
try {
    [IO.File]::WriteAllText($marker,'invalid')
    Reject { & $check -Project $project -GraphicsBackend d3d12 } 'proof does not match'
} finally { [IO.File]::WriteAllBytes($marker,$original) }
& "$PSScriptRoot/test-profiles.ps1" -Project $project -GraphicsBackend d3d12 | Tee-Object "$run/duo.log"
if ($Launch) {
    Assert-Launch 'play' @($templates,'-Action','Play','-Project',$project,'-GraphicsBackend','d3d12') $game (Split-Path $game)
    foreach ($kind in 'live','code-live') {
        $guid=[guid]::NewGuid().ToString('N')
        $session=[IO.Path]::GetFullPath("$root/build/graph-preview/$guid")
        $options=@($live,'-Project',$project,'-Launch','-Session',$guid,'-GraphicsBackend','d3d12')
        if ($kind -eq 'code-live') { $options+='-WatchCode' }
        Assert-Launch $kind $options "$session\native\LivePlayer.exe" $session
    }
}
"Preview bridge passed: $run"
