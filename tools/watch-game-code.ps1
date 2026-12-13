#requires -Version 7.5
# Local developer loop only. Do not source this file from an installed player.
function New-CodeWatch([string]$GameDir,[string]$NativeDir) {
    $initial=Get-Content -Raw -LiteralPath "$NativeDir/source.json" | ConvertFrom-Json
    [ordered]@{
        Project=$GameDir; Native=$NativeDir; Applied=$initial.digest; Observed=$initial.digest
        Dirty=$true; Error=''; Job=$null; Generation=0; Pending=$false; TimedOut=$false
        Acknowledged=0; Timer=[Diagnostics.Stopwatch]::new()
    }
}
function Close-CodeWatch($State) {
    if ($State.Job) {
        try { Stop-Job $State.Job } finally { Remove-Job $State.Job -Force; $State.Job=$null }
    }
}
function Update-CodeWatch($State) {
    if ($State.Job) {
        if ($State.Job.State -notin 'Completed','Failed','Stopped') { return }
        $job=$State.Job
        try {
            $result=@(Receive-Job $job -ErrorAction Stop)
            $result
            if ($job.State -ne 'Completed' -or !$result.Count -or
                $result[-1] -cnotlike "code-ready=$($State.Generation) *") { throw 'Compiler did not publish a new generation' }
            $State.Pending=$true
            $State.TimedOut=$false
            $State.Timer.Restart()
        } catch {
            Write-Warning "code-failed=$($State.Generation) keeping current game: $($_.Exception.Message)"
        } finally {
            Remove-Job $job -Force
            $State.Job=$null
            $State.Dirty=$true
        }
    }
    if ($State.Pending) {
        $statusPath="$($State.Native)/code.status"
        $ack=''
        # Only a reply to the generation in flight can retire a module.
        try {
            if ([IO.File]::Exists($statusPath)) {
                $info=Get-Item -LiteralPath $statusPath -Force
                if (!$info.LinkType -and $info.Length -le 32) { $ack=[IO.File]::ReadAllText($statusPath) }
            }
        } catch [IO.IOException] { return }
        if ($ack -ceq "accepted:$($State.Generation)") {
            $previous=$State.Acknowledged
            $State.Acknowledged=$State.Generation
            $State.Applied=$State.Observed
            "code-accepted=$($State.Generation) digest=$($State.Applied)"
        } elseif ($ack -ceq "rejected:$($State.Generation)") {
            $previous=$State.Generation
            Write-Warning "code-rejected=$previous keeping current game"
        } else {
            if (!$State.TimedOut -and $State.Timer.Elapsed.TotalSeconds -ge 15) {
                Write-Warning "Waiting for player to acknowledge generation $($State.Generation)"
                $State.TimedOut=$true
            }
            return
        }
        $State.Pending=$false
        if ($previous -gt 0) {
            # The owned preview directory is fresh. Delete only an acknowledged
            # retired file, never the active DLL or any other project artifact.
            $old=Join-Path $State.Native "game-$previous.dll"
            try {
                if ([IO.File]::Exists($old) -and !(Get-Item -LiteralPath $old -Force).LinkType) {
                    [IO.File]::Delete($old)
                }
            } catch { Write-Warning "Retired generation $previous could not be removed" }
        }
    }
    if (!$State.Dirty) { return }
    $State.Dirty=$false
    try {
        $scan=& "$PSScriptRoot/reload-schema.ps1" -Source "$($State.Project)/src" -PackageRoot $State.Project -DigestOnly
        $State.Error=''
    } catch {
        if ($State.Error -cne $_.Exception.Message) {
            $State.Error=$_.Exception.Message
            Write-Warning "Source scan failed: $($State.Error)"
        }
        return
    }
    if ($State.Observed -ceq $scan.Digest) { return }
    $State.Observed=$scan.Digest
    if ($State.Applied -ceq $scan.Digest) { return }
    $State.Generation++
    "code-start=$($State.Generation) digest=$($State.Observed)"
    $State.Job=Start-ThreadJob -ArgumentList $PSScriptRoot,$State.Project,$State.Native,$State.Generation,$State.Observed -ScriptBlock {
        param($Tools,$Project,$Native,$Generation,$Digest)
        $ErrorActionPreference='Stop'
        & "$Tools/build-reload.ps1" -Project $Project -NativeDir $Native -Generation $Generation -ExpectedDigest $Digest
    }
}
