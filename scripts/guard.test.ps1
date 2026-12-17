# pwsh -NoProfile -File ./scripts/guard.test.ps1
# All cache fixtures live inside a disposable run. No compiler required.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/guard.ps1"
$sandbox = New-BeRunCache
try {
    $scripts = New-Item (Join-Path $sandbox.FullName 'scripts') -ItemType Directory
    Copy-Item -LiteralPath "$PSScriptRoot/guard.ps1" -Destination $scripts.FullName
    & {
        . (Join-Path $scripts.FullName 'guard.ps1')
        $pwsh = Join-Path $PSHOME 'pwsh.exe'
        $probe = @'
$child = Start-Process pwsh -ArgumentList '-NoProfile -Command Start-Sleep -Seconds 25' -PassThru -WindowStyle Hidden
$child.Id
'@
        foreach ($mode in 'exit', 'timeout') {
            $command = $probe
            if ($mode -eq 'timeout') { $command += '; Start-Sleep -Seconds 25' }
            $childId = $null
            try {
                Invoke-BeProcess $pwsh @('-NoProfile','-Command',$command) 5 |
                    ForEach-Object { $childId = [int]$_ }
                if ($mode -eq 'timeout') { throw 'deadline was ignored' }
            } catch {
                if ($mode -ne 'timeout' -or $_ -notlike '*timed out*') { throw }
            }
            if (!$childId) { throw "no probe process observed ($mode)" }
            Start-Sleep -Milliseconds 200
            if (Get-Process -Id $childId -ErrorAction SilentlyContinue) { throw "orphan $childId ($mode)" }
            "ok $mode left no child running"
        }
        # Terminate only the owning shell. The descendant must go away even
        # though that shell never executes its PowerShell finally block.
        $info = [Diagnostics.ProcessStartInfo]::new($pwsh)
        $info.WorkingDirectory = $sandbox.FullName
        $info.RedirectStandardOutput = $true
        $info.KillOnParentExit = $true
        $info.ArgumentList.Add('-NoProfile')
        $info.ArgumentList.Add('-Command')
        $info.ArgumentList.Add(@'
. ./scripts/guard.ps1
Invoke-BeProcess (Join-Path $PSHOME 'pwsh.exe') @('-NoProfile','-Command','$PID; Start-Sleep -Seconds 25') 30
'@)
        $owner = [Diagnostics.Process]::Start($info)
        try {
            $line = $owner.StandardOutput.ReadLineAsync().WaitAsync([TimeSpan]::FromSeconds(10))
            $descendant = [int]$line.GetAwaiter().GetResult()
            if (!$descendant) { throw 'no owned probe process' }
            $owner.Kill()
            [void]$owner.WaitForExit(2000)
            Start-Sleep -Milliseconds 250
            if (Get-Process -Id $descendant -ErrorAction SilentlyContinue) { throw "orphan $descendant" }
            if ((Invoke-BeCacheMaintenance -RetentionHours 0).Removed -ne 1) { throw 'unreleased owner lease' }
            'ok forced parent exit released process tree and lease'
        } finally { $owner.Dispose() }
        try {
            Invoke-BeProcess $pwsh @('-NoProfile','-Command','exit 7')
            throw 'nonzero exit lost'
        } catch {
            if ($_ -notlike '*failed with exit code 7*') { throw }
        }
        'ok nonzero exit detected'
        $stdin=Join-Path $sandbox.FullName 'input.json'
        $stderr=Join-Path $sandbox.FullName 'errors.log'
        $body='{"asset":"场景/灯光"}'
        [IO.File]::WriteAllText($stdin,$body)
        $echo='[Console]::InputEncoding=[Text.Encoding]::UTF8; [Console]::Out.WriteLine([Console]::In.ReadToEnd()); [Console]::Error.WriteLine("diagnostic")'
        $actual=Invoke-BeProcess $pwsh @('-NoProfile','-Command',$echo) 15 -InputFile $stdin -ErrorFile $stderr
        if ($actual -cne $body -or [IO.File]::ReadAllText($stderr).Trim() -cne 'diagnostic') {
            throw 'stdin or stderr was corrupted'
        }
        try {
            Invoke-BeProcess $pwsh @('-NoProfile','-Command','exit 0') 10 -ErrorFile $stderr
            throw 'existing file was overwritten'
        } catch {
            if ($_.Exception.GetBaseException() -isnot [IO.IOException]) { throw }
        }
        'ok UTF-8 input and separate stderr, no overwrite'

        $rootPath = Get-BeCacheRoot
        $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($rootPath))
        $floor = [int][Math]::Ceiling($drive.AvailableFreeSpace / 1MB) + 1024
        try {
            Invoke-BeProcess $pwsh @('-NoProfile','-Command','exit 7') -MinFreeMiB $floor
            throw 'free space check lost'
        } catch {
            if ($_ -notlike "*Less than $floor MiB free*") { throw }
        }
        'ok insufficient disk space refused'
        $slots = @()
        try {
            foreach ($i in 1..2) {
                $slots += [IO.File]::Open((Join-Path $rootPath "slot-$i"), 'OpenOrCreate', 'ReadWrite', 'None')
            }
            Invoke-BeProcess $pwsh @('-NoProfile','-Command','exit 7')
            throw 'concurrency limit lost'
        } catch {
            if ($_ -notlike '*already running two*') { throw }
        } finally { foreach ($slot in $slots) { $slot.Dispose() } }
        'ok concurrency bound'
        if (Get-ChildItem $rootPath -Directory) { throw 'per-command scratch left over' }

        $active = New-BeRunCache
        try {
            $foreign = New-Item (Join-Path $rootPath ('run-' + [guid]::NewGuid().ToString('N'))) -ItemType Directory
            $stale = New-BeRunCache
            $stale.Lease.Dispose()
            if ((Invoke-BeCacheMaintenance).Removed) { throw 'retention ignored' }
            [IO.Directory]::SetLastWriteTimeUtc($stale.FullName, [datetime]::UtcNow.AddHours(-25))
            if ((Invoke-BeCacheMaintenance).Removed -ne 1) { throw 'expired cache retained' }
            if ((Invoke-BeCacheMaintenance -RetentionHours 0).Removed) { throw 'removed protected directory' }
            if (!(Test-Path -LiteralPath $active.FullName) -or !(Test-Path -LiteralPath $foreign.FullName)) {
                throw 'live or unowned directory lost'
            }
            'ok stale, recent, active and unowned caches'
        } finally { Close-BeRunCache $active }
    }
} finally { Close-BeRunCache $sandbox }
