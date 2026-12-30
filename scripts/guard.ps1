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
        if ($request.reportPlayer) { [Console]::Out.WriteLine("editor-play-pid=$($child.Id)") }
        if ($stream) {
            # The outer guard still enforces the whole wall-clock deadline
            # when a failed reader leaves the input pipe full.
            try {
                try { $stream.CopyTo($child.StandardInput.BaseStream) }
                finally { $child.StandardInput.Close() }
            } catch [IO.IOException] {
                # Argument validation can reject a request before consuming stdin.
                # Keep the child's failure code. A successful short read still fails.
                if (!$child.WaitForExit(500) -or $child.ExitCode -eq 0) { throw }
            }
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

function Get-BeInstalledBundle {
    $explicit=$env:BLACKENGINE_BUNDLE
    if (!$explicit -and ![IO.Directory]::Exists("$PSScriptRoot/../bootstrap")) {return ''}
    if ($explicit -and ![IO.Path]::IsPathFullyQualified($explicit)) {throw 'BLACKENGINE_BUNDLE must be an absolute trusted local installation directory'}
    . "$PSScriptRoot/../tools/bootstrap/runtime.ps1"
    $bundle=Get-BeRuntimeBundle $explicit
    Assert-BeRuntimePath $bundle
    if (![IO.File]::Exists("$bundle/runtime.json")) {throw "Incomplete BlackEngine installation for $(Get-BeBootstrapTarget): missing runtime.json"}
    return $bundle
}

function Get-BeInstalledData {
    if ($env:BLACKENGINE_RUNTIME_ROOT) {
        if (![IO.Path]::IsPathFullyQualified($env:BLACKENGINE_RUNTIME_ROOT)) {throw 'BLACKENGINE_RUNTIME_ROOT must be an absolute private path'}
        $private=[IO.Path]::GetFullPath($env:BLACKENGINE_RUNTIME_ROOT)
    } else {
        $local=[Environment]::GetFolderPath('LocalApplicationData','DoNotVerify')
        if (!$local) {throw 'No user storage available. Set BLACKENGINE_RUNTIME_ROOT to a private directory.'}
        $private=Join-Path $local 'BlackEngine/toolchains'
    }
    . "$PSScriptRoot/../tools/bootstrap/runtime.ps1"
    Assert-BeRuntimePath $private
    return $private
}

function Get-BeInstalledApp([string]$Name) {
    $bundle=Get-BeInstalledBundle
    if (!$bundle) {return $null}
    . "$PSScriptRoot/../tools/resolve-gui.ps1"
    . "$PSScriptRoot/../tools/bootstrap/runtime.ps1"
    . "$PSScriptRoot/../tools/bootstrap/apps.ps1"
    Get-BeBundledApp -Name $Name -Bundle $bundle
}

function Initialize-BeToolchain {
    param([string]$Mirror=$env:BLACKENGINE_MIRROR,[switch]$Offline,[switch]$Verify,[ValidateRange(1,4)][int]$Jobs=2)
    $bundle=Get-BeInstalledBundle
    if (!$bundle) {throw 'No desktop runtime manifest in this source tree. Use an engine installation or a trusted local bundle.'}
    $options=@{Bundle=$bundle;Root=Get-BeInstalledData;Mirror=$Mirror;Action='Prepare';Jobs=$Jobs;Offline=($Offline -or $env:BLACKENGINE_OFFLINE -ceq '1')}
    if ($Verify) {$options.Action='Verify'}
    $report=& "$PSScriptRoot/../tools/bootstrap.ps1" @options | ConvertFrom-Json -DateKind String
    if (!$report.ok -or !$report.wangExe -or !$report.wangHome) {throw 'No verified Wang runtime available'}
    $env:WANG_HOME=$report.wangHome
    return $report
}

function Get-Wang {
    # A missing target capability must never switch compiler selection.
    param([string]$WangExe)
    . "$PSScriptRoot/scoped-wang.ps1"
    $engineRoot=Split-Path $PSScriptRoot
    # Check target scope before any previous bundled bootstrap can run.
    $null=Get-BeScopedWang $engineRoot (Get-BeScopedHostTarget)
    if (Get-BeInstalledBundle) {
        # Historical installed bundle cannot run bootstrap or select older bytes.
        $full=Get-Content -LiteralPath (Join-Path $engineRoot 'editor/wang-release.json') -Raw | ConvertFrom-Json -AsHashtable
        Assert-BeCurrentFullWang $engineRoot $full
        return (Assert-BeScopedCompiler $engineRoot (Initialize-BeToolchain).wangExe)
    }
    $execute=[IO.UnixFileMode]'UserExecute,GroupExecute,OtherExecute'
    if (!$WangExe) { $WangExe=$env:WANG_EXE }
    if ($WangExe) {
        $file=Get-Item -LiteralPath $WangExe -ErrorAction SilentlyContinue
        if ($file -isnot [IO.FileInfo] -or ![IO.File]::Exists($file.FullName) -or
            ($IsWindows -and $file.Extension -ine '.exe') -or
            (!$IsWindows -and !([IO.File]::GetUnixFileMode($file.FullName) -band $execute))) {
            throw "Invalid WANG_EXE: $WangExe"
        }
        return (Assert-BeScopedCompiler $engineRoot $file.FullName)
    }
    # Only absolute PATH entries qualify. Do not search the checkout or Wang build outputs.
    $name=if ($IsWindows) { 'wang.exe' } else { 'wang' }
    $dirs=@(([string]$env:PATH).Split([IO.Path]::PathSeparator))
    if ($IsMacOS -and $env:HOME) { $dirs+="$env:HOME/.local/bin" }
    $checkout=[IO.Path]::GetFullPath("$PSScriptRoot/..") + [IO.Path]::DirectorySeparatorChar
    foreach ($dir in $dirs) {
        if (![IO.Path]::IsPathFullyQualified($dir)) { continue }
        $candidate=[IO.Path]::GetFullPath([IO.Path]::Combine($dir,$name))
        if ($candidate.StartsWith($checkout,[StringComparison]::OrdinalIgnoreCase) -or
            $candidate -match '[/\\]target[/\\](debug|release)[/\\]' -or ![IO.File]::Exists($candidate)) { continue }
        if (!$IsWindows -and !([IO.File]::GetUnixFileMode($candidate) -band $execute)) { continue }
        return (Assert-BeScopedCompiler $engineRoot $candidate)
    }
    throw "Missing global $name. Install the exact qualified Wang 1.0.11 target on PATH or set WANG_EXE."
}

function Get-BeWangLibraries {
    # Official Wang libraries follow the resolved compiler installation, never
    # a hardcoded ../wang/libraries sibling path (WANG_EXE may live anywhere).
    param([string]$WangExe = '')
    $candidates = [Collections.Generic.List[string]]::new()
    if ($env:WANG_LIBRARIES) { $candidates.Add([string]$env:WANG_LIBRARIES) }
    if ($env:WANG_HOME) { $candidates.Add((Join-Path $env:WANG_HOME 'libraries')) }
    if ($WangExe) {
        $exe = Get-Item -LiteralPath $WangExe -ErrorAction SilentlyContinue
        if ($exe -is [IO.FileInfo]) {
            if ($exe.LinkType) { $exe = $exe.ResolveLinkTarget($true) }
            $dir = $exe.DirectoryName
            for ($i = 0; $i -lt 4; $i++) {
                $candidates.Add((Join-Path $dir 'libraries'))
                $dir = [IO.Path]::GetDirectoryName($dir)
                if (!$dir) { break }
            }
        }
    }
    foreach ($candidate in $candidates) {
        if (!$candidate -or $candidate.Contains('..')) { continue }
        try { $full = [IO.Path]::GetFullPath($candidate) } catch { continue }
        if (Test-Path -LiteralPath (Join-Path $full 'libraries.json') -PathType Leaf) {
            return [pscustomobject]@{ Ok = $true; Path = $full; Source = 'resolved' }
        }
    }
    return [pscustomobject]@{ Ok = $false; Path = ''; Source = 'unavailable' }
}

function Get-BeCacheRoot {
    $path = Split-Path -Parent $PSScriptRoot
    if (Get-BeInstalledBundle) {$path=Get-BeInstalledData}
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
        [ValidateRange(0, 30)][int]$SlotWaitSeconds = 0,
        [switch]$EditorShell,
        [switch]$ReportPlayer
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
        if ($EditorShell) {
            # A project may control its working directory and PATH. Hand
            # the Editor our exact pwsh, only in this child's environment.
            $exe=[IO.FileInfo]::new($pwshHost)
            if ($exe.LinkTarget) {$exe=$exe.ResolveLinkTarget($true)}
            if (!$exe -or !$exe.Exists -or $exe -isnot [IO.FileInfo]) {throw 'Editor requires the current pwsh executable'}
            $info.Environment['BLACKENGINE_PWSH']=$exe.FullName
        }
        $info.Environment['BE_CHILD_REQUEST'] = ConvertTo-Json -Compress -Depth 5 -InputObject @{
            exe = $FilePath; argv = $ArgumentList; timeout = $TimeoutSeconds; inputFile = $InputFile
            testQueue = $TestQueue; reportPlayer = $ReportPlayer.IsPresent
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
        if ($process.ExitCode -ne 0) {
            $failure=[InvalidOperationException]::new("$FilePath failed with exit code $($process.ExitCode)")
            if ($EditorShell) { $failure.Data['BlackEngine.EditorExit']=$process.ExitCode }
            throw $failure
        }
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
