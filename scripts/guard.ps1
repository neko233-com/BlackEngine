#requires -Version 7.5
# Dot-source from BlackEngine commands. One short-lived pwsh parent per invocation
# gives the Windows kill-on-parent-exit job a lifetime independent of the shell.
param([switch]$RunChild)

if ($RunChild) {
    $ErrorActionPreference = 'Stop'
    $request = ConvertFrom-Json -InputObject $env:BE_CHILD_REQUEST
    Remove-Item Env:BE_CHILD_REQUEST
    $info = [Diagnostics.ProcessStartInfo]::new($request.exe)
    # Wang workers inherit the launcher's lower priority on Windows.
    if ([IO.Path]::GetFileNameWithoutExtension($request.exe) -in 'wang','warm') {
        [Diagnostics.Process]::GetCurrentProcess().PriorityClass = 'BelowNormal'
        # Deep editor module graphs can overflow default Rust worker stacks.
        if (!$env:RUST_MIN_STACK) { $info.Environment['RUST_MIN_STACK']='67108864' }
    }
    if ($null -ne $info.PSObject.Properties['KillOnParentExit']) { $info.KillOnParentExit = $true }
    $info.WorkingDirectory = $PWD.Path
    foreach ($arg in $request.argv) { $info.ArgumentList.Add($arg) }
    $stream=$child=$null
    try {
        if ($request.inputFile) {
            $stream=[IO.File]::OpenRead($request.inputFile)
            $info.RedirectStandardInput=$true
        }
        $child = [Diagnostics.Process]::Start($info)
        if ($stream) {
            # The outer guard still enforces the whole wall-clock deadline
            # when a failed reader leaves the input pipe full.
            try { $stream.CopyTo($child.StandardInput.BaseStream) }
            finally { $child.StandardInput.Close() }
        }
        if (!$child.WaitForExit($request.timeout * 1000)) {
            [Console]::Error.WriteLine("BlackEngine child timed out after $($request.timeout)s")
            exit 124
        }
        if ($child.ExitCode -ne 0 -or !$request.testQueue) { exit $child.ExitCode }
        # One short-lived job parent for a bounded sequence of isolated Wang
        # tests. The outer watchdog keeps a single deadline across the queue.
        foreach ($test in $request.testQueue) {
            $child.Dispose()
            $info.ArgumentList.Clear()
            foreach ($arg in $test.argv) { $info.ArgumentList.Add($arg) }
            $child = [Diagnostics.Process]::Start($info)
            if (!$child.WaitForExit($request.timeout * 1000)) { exit 124 }
            if ($child.ExitCode -ne 0) { exit $child.ExitCode }
        }
        exit 0
    } finally {
        if ($stream) { $stream.Dispose() }
        if ($child) { $child.Dispose() }
    }
}

. (Join-Path $PSScriptRoot 'platform.ps1')

function Get-Wang {
    # The pinned workflows executable has no native `build` command. Only
    # generated native hosts and reload DLLs need the emitter toolchain.
    param([switch]$CppEmitter)
    if ($env:WANG_EXE) {
        if (!(Test-Path -LiteralPath $env:WANG_EXE -PathType Leaf)) { throw "Invalid WANG_EXE: $env:WANG_EXE" }
        return (Get-Item -LiteralPath $env:WANG_EXE).FullName
    }
    $workflows = Join-Path $PSScriptRoot '../build/toolchain/workflows/wang.exe'
    if (!$CppEmitter -and (Test-Path -LiteralPath $workflows -PathType Leaf)) {
        if ((Get-FileHash -LiteralPath $workflows -Algorithm SHA256).Hash -ne '141377185BDE008133C7BC79DAC8CFB88EB133962FA32C8B6D044CF70034002B') {
            throw 'Workflow compiler hash mismatch. Select a trusted compiler with WANG_EXE.'
        }
        return (Get-Item -LiteralPath $workflows).FullName
    }
    $local = Join-Path $PSScriptRoot '../build/toolchain/wang.exe'
    if (Test-Path -LiteralPath $local -PathType Leaf) {
        $digest = (Get-FileHash -LiteralPath $local -Algorithm SHA256).Hash
        if ($digest -ne '269F9B8B4F9DEE4D1E62D8D959142FD9EEA4C0ECB604CC1586C1AFA6C2948478') {
            throw 'Local compiler hash mismatch. Set WANG_EXE explicitly to select another compiler.'
        }
        return (Get-Item -LiteralPath $local).FullName
    }
    foreach ($repo in @("$PSScriptRoot/../../wang", "$HOME/Desktop/Code/neko233-Projects/wang")) {
        foreach ($profile in 'release', 'debug') {
            foreach ($name in 'wang.exe', 'wang') {
                $candidate = Join-Path $repo "target/$profile/$name"
                if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                    return (Get-Item -LiteralPath $candidate).FullName
                }
            }
        }
    }
    throw 'wang not found. Set WANG_EXE to the compiler executable.'
}

function Get-BeCacheRoot {
    $path = Split-Path -Parent $PSScriptRoot
    foreach ($name in '.wang-tmp', 'be-guard') {
        $path = Join-Path $path $name
        $dir = [IO.Directory]::CreateDirectory($path)
        if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing linked cache: $path" }
    }
    return $dir.FullName
}

function New-BeRunCache {
    $name = 'run-' + [Guid]::NewGuid().ToString('N')
    $run = New-Item -Path (Join-Path (Get-BeCacheRoot) $name) -ItemType Directory -ErrorAction Stop
    $lease = [IO.File]::Open((Join-Path $run.FullName '.be-owner'), 'CreateNew', 'Write', 'None')
    try {
        $lease.Write([Text.Encoding]::ASCII.GetBytes($name))
        $lease.Flush()
        return [pscustomobject]@{ FullName = $run.FullName; Lease = $lease }
    } catch {
        $lease.Dispose()
        throw
    }
}

function Close-BeRunCache($Run) {
    $Run.Lease.Dispose()
    if (!(Remove-BeRunCache $Run.FullName)) { Write-Warning "Deferred cache cleanup: $($Run.FullName)" }
}

# Git local clone fixtures can share read-only objects within a single lease.
# Attributes are shared by all names. Only clear them if every volume-relative
# name belongs to the preflighted file set. Never use command output as a
# deletion path. Missing, incomplete or unrecognizable output defers cleanup.
function Test-BeLocalHardLinks([string]$File,[Collections.Generic.HashSet[string]]$Owned) {
    if ($File -cnotmatch '^[a-zA-Z]:\\') { return $false }
    $info = [Diagnostics.ProcessStartInfo]::new([IO.Path]::Combine([Environment]::SystemDirectory,'fsutil.exe'))
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    if ($null -ne $info.PSObject.Properties['KillOnParentExit']) { $info.KillOnParentExit = $true }
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    foreach ($arg in 'hardlink','list',$File) { $info.ArgumentList.Add($arg) }
    $child = $null
    try {
        $child = [Diagnostics.Process]::Start($info)
        $stdout = $child.StandardOutput.ReadToEndAsync()
        $stderr = $child.StandardError.ReadToEndAsync()
        if (!$child.WaitForExit(3000)) {
            $child.Kill($true)
            return $false
        }
        if ($child.ExitCode -ne 0 -or $stderr.GetAwaiter().GetResult().Length) { return $false }
        $lines = $stdout.GetAwaiter().GetResult().TrimEnd([char[]]@(13,10)) -split '\r?\n'
        $names = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($line in $lines) {
            if (!$Owned.Contains($line) -or !$names.Add($line)) { return $false }
        }
        return $names.Count -ge 2 -and $names.Contains($File.Substring(2))
    } catch {
        return $false
    } finally {
        if ($child) { $child.Dispose() }
    }
}

function Remove-BeRunCache([string]$Path) {
    try {
        # Validate the literal, fully qualified direct child before touching it.
        if (![IO.Path]::IsPathFullyQualified($Path)) { return $false }
        $root = Get-BeCacheRoot
        $pathName = [IO.Path]::TrimEndingDirectorySeparator($Path)
        $name = [IO.Path]::GetFileName($pathName)
        $expected = [IO.Path]::Combine($root, $name)
        if ($name -cnotmatch '\Arun-[0-9a-f]{32}\z' -or
            ![StringComparer]::OrdinalIgnoreCase.Equals($pathName, $expected)) { return $false }
        $dir = Get-Item -LiteralPath $expected -Force -ErrorAction Stop
        $link = [IO.FileAttributes]::ReparsePoint
        if ($dir -isnot [IO.DirectoryInfo] -or $dir.Name -cne $name -or
            $dir.Parent.FullName -ne $root -or ($dir.Attributes -band $link)) { return $false }
        $marker = [IO.Path]::Combine($expected, '.be-owner')
        $owner = Get-Item -LiteralPath $marker -Force -ErrorAction Stop
        if ($owner -isnot [IO.FileInfo] -or $owner.Name -cne '.be-owner' -or
            ($owner.Attributes -band $link) -or $owner.LinkType) { return $false }

        # A live owner or another sweeper denies this open. Keep it exclusive
        # through preflight and every payload deletion, including nested runs.
        $lease = [IO.File]::Open($marker, 'Open', 'Read', 'None')
        try {
            if ($lease.Length -ne $name.Length) { return $false }
            $bytes = [byte[]]::new($name.Length)
            $lease.ReadExactly($bytes, 0, $bytes.Length)
            if ([Text.Encoding]::ASCII.GetString($bytes) -cne $name) { return $false }

            # Enumerate one level at a time. Never enqueue a linked directory
            # and never remove even one payload entry if preflight finds a link.
            $dirs = [Collections.Generic.List[IO.DirectoryInfo]]::new()
            $files = [Collections.Generic.List[IO.FileInfo]]::new()
            $dirs.Add($dir)
            for ($i = 0; $i -lt $dirs.Count; $i++) {
                $parent = $dirs[$i]
                if ([IO.File]::GetAttributes($parent.FullName) -band $link) { return $false }
                foreach ($entry in $parent.EnumerateFileSystemInfos()) {
                    if ($entry.Attributes -band $link) { return $false }
                    if ($i -eq 0 -and $entry.Name -ceq '.be-owner') { continue }
                    if ($entry -is [IO.DirectoryInfo]) { $dirs.Add($entry) }
                    else { $files.Add($entry) }
                }
            }
            $owned = $null
            foreach ($file in $files) {
                $attributes = [IO.File]::GetAttributes($file.FullName)
                if ($attributes -band $link) { return $false }
                if ($attributes -band [IO.FileAttributes]::ReadOnly) {
                    $kind = (Get-Item -LiteralPath $file.FullName -Force -ErrorAction Stop).LinkType
                    if ($kind) {
                        if ($kind -ne 'HardLink') { return $false }
                        if (!$owned) {
                            $owned = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
                            foreach ($item in $files) { [void]$owned.Add($item.FullName.Substring(2)) }
                        }
                        if (!(Test-BeLocalHardLinks $file.FullName $owned)) { return $false }
                    }
                    [IO.File]::SetAttributes($file.FullName, $attributes -bxor [IO.FileAttributes]::ReadOnly)
                }
                [IO.File]::Delete($file.FullName)
            }
            for ($i = $dirs.Count - 1; $i -gt 0; $i--) {
                $child = $dirs[$i].FullName
                if ([IO.File]::GetAttributes($child) -band $link) { return $false }
                [IO.Directory]::Delete($child, $false)
            }
            $remaining = $dir.GetFileSystemInfos()
            if ($remaining.Length -ne 1 -or $remaining[0].Name -cne '.be-owner') { return $false }
        } finally { $lease.Dispose() }

        # Keep the original marker until even a busy empty root is gone.
        # Non-overwriting moves can only restore this run's own verified file.
        $pending = [IO.Path]::Combine($root, ".be-release-$name-$([guid]::NewGuid().ToString('N'))")
        [IO.File]::Move($marker, $pending)
        try {
            [IO.Directory]::Delete($expected, $false)
        } catch {
            $dir.Refresh()
            if ($dir.Exists -and !($dir.Attributes -band $link)) {
                [IO.File]::Move($pending, $marker)
            }
            return $false
        }
        [IO.File]::Delete($pending)
        return $true
    } catch [IO.IOException], [UnauthorizedAccessException], [System.Management.Automation.ItemNotFoundException] {
        return $false
    }
}

function Invoke-BeCacheMaintenance {
    param([ValidateRange(0, 87600)][int]$RetentionHours = 24)
    $rootPath = Get-BeCacheRoot
    $cutoff = [DateTime]::UtcNow.AddHours(-$RetentionHours)
    $removed = 0
    foreach ($dir in Get-ChildItem -LiteralPath $rootPath -Directory -Force -Filter 'run-*') {
        if ($dir.LastWriteTimeUtc -lt $cutoff -and (Remove-BeRunCache $dir.FullName)) { $removed++ }
    }
    [pscustomobject]@{ Cache = $rootPath; Removed = $removed; RetentionHours = $RetentionHours }
}

function Invoke-BeProcess {
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [string[]]$ArgumentList = @(),
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 300,
        [ValidateRange(1, 2147483647)][int]$MinFreeMiB = 2048,
        [string]$InputFile,
        [string]$ErrorFile,
        [object[]]$TestQueue,
        [ValidateRange(0, 30)][int]$SlotWaitSeconds = 0
    )
    $ErrorActionPreference = 'Stop'
    if ($PSVersionTable.PSVersion -lt [version]'7.7') { throw 'BlackEngine process guard requires pwsh 7.7+' }
    if (!$IsWindows -and !$IsMacOS -and !$IsLinux) { throw 'BlackEngine process guard supports Windows, macOS and Linux' }
    if ($TestQueue) {
        if ($InputFile -or $TestQueue.Count -gt 31 -or !$ArgumentList.Count -or $ArgumentList[0] -cne 'test') {
            throw 'Expected up to 32 test commands without stdin'
        }
        foreach ($test in $TestQueue) {
            if ($test.argv -isnot [array] -or !$test.argv.Count -or $test.argv[0] -cne 'test') {
                throw 'Invalid test queue entry'
            }
        }
    }
    if ($InputFile) {
        $inputItem=Get-Item -LiteralPath $InputFile -ErrorAction Stop
        if ($inputItem -isnot [IO.FileInfo]) { throw "Expected a regular file: $InputFile" }
        $InputFile=$inputItem.FullName
    }
    $rootPath = Get-BeCacheRoot
    $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($rootPath))
    $slot = $null
    # A short bounded wait preserves an expensive AOT build if a sibling
    # verification grabs the slot between compilation and replay.
    $slotTimer = [Diagnostics.Stopwatch]::StartNew()
    do {
        foreach ($i in 1..2) {
            try {
                $slot = [IO.File]::Open((Join-Path $rootPath "slot-$i"), 'OpenOrCreate', 'ReadWrite', 'None')
                break
            } catch [IO.IOException] {}
        }
        if ($slot -or $slotTimer.Elapsed.TotalSeconds -ge $SlotWaitSeconds) { break }
        Start-Sleep -Milliseconds 100
    } while ($true)
    if (!$slot) { throw 'BlackEngine is already running two guarded commands in this workspace' }
    $run = $process = $errorWriter = $null
    try {
        if ($ErrorFile) {
            $path=[IO.Path]::GetFullPath($ErrorFile,$PWD.Path)
            $errorWriter=[IO.StreamWriter]::new([IO.File]::Open($path,'CreateNew','Write','Read'),[Text.UTF8Encoding]::new($false))
        }
        Invoke-BeCacheMaintenance | Out-Null
        if ($drive.AvailableFreeSpace -lt $MinFreeMiB * 1MB) { throw "Less than $MinFreeMiB MiB free on $drive" }
        $run = New-BeRunCache

        $pwshHost = Join-Path $PSHOME $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
        $info = [Diagnostics.ProcessStartInfo]::new($pwshHost)
        foreach ($arg in '-NoProfile', '-NonInteractive', '-File', "$PSScriptRoot/guard.ps1", '-RunChild') {
            $info.ArgumentList.Add($arg)
        }
        if ($null -ne $info.PSObject.Properties['KillOnParentExit']) { $info.KillOnParentExit = $true }
        $info.WorkingDirectory = $PWD.Path
        $info.Environment['BE_CHILD_REQUEST'] = ConvertTo-Json -Compress -Depth 5 -InputObject @{
            exe = $FilePath; argv = $ArgumentList; timeout = $TimeoutSeconds; inputFile = $InputFile
            testQueue = $TestQueue
        }
        foreach ($key in 'TEMP','TMP','TMPDIR') { $info.Environment[$key] = $run.FullName }
        $info.RedirectStandardOutput = $true
        $info.RedirectStandardError = $true
        $info.StandardOutputEncoding = $info.StandardErrorEncoding = [Text.Encoding]::UTF8
        $timer = [Diagnostics.Stopwatch]::StartNew()
        $process = [Diagnostics.Process]::Start($info)
        # Read both pipes concurrently. Keep only one pending line per stream.
        $streams = @($process.StandardOutput, $process.StandardError)
        $reads = @($streams[0].ReadLineAsync(), $streams[1].ReadLineAsync())
        $nextPoll = 0
        $nextSweep = 300000
        while ($reads.Count -or !$process.HasExited) {
            if ($timer.ElapsedMilliseconds -ge $nextPoll) {
                if ($timer.Elapsed.TotalSeconds -gt $TimeoutSeconds) { throw "$FilePath timed out after ${TimeoutSeconds}s" }
                if ($timer.ElapsedMilliseconds -ge $nextSweep) {
                    Invoke-BeCacheMaintenance | Out-Null
                    $nextSweep = $timer.ElapsedMilliseconds + 300000
                }
                if ($drive.AvailableFreeSpace -lt $MinFreeMiB * 1MB) { throw "Less than $MinFreeMiB MiB free on $drive" }
                $nextPoll = $timer.ElapsedMilliseconds + 250
            }
            if (!$reads.Count) { [void]$process.WaitForExit(100); continue }
            $n = [Threading.Tasks.Task]::WaitAny([Threading.Tasks.Task[]]$reads, 100)
            if ($n -lt 0) { continue }
            $line = $reads[$n].GetAwaiter().GetResult()
            if ($null -eq $line) {
                $streams = @($streams | Where-Object { $_ -ne $streams[$n] })
                $reads = @($reads | Where-Object { $_ -ne $reads[$n] })
            } else {
                if ($errorWriter -and $streams[$n] -eq $process.StandardError) {
                    $errorWriter.WriteLine($line)
                } else { $line }
                $reads[$n] = $streams[$n].ReadLineAsync()
            }
        }
        if ($process.ExitCode -ne 0) { throw "$FilePath failed with exit code $($process.ExitCode)" }
    } finally {
        try {
            if ($process -and !$process.HasExited) {
                $process.Kill($true)
                [void]$process.WaitForExit(5000)
            }
        } finally {
            if ($process) { $process.Dispose() }
            $slot.Dispose()
            try { if ($errorWriter) { $errorWriter.Dispose() } }
            finally { if ($run) { Close-BeRunCache $run } }
        }
    }
}

. (Join-Path $PSScriptRoot 'build-cache.ps1')
