#requires -Version 7.7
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
    $info.KillOnParentExit = $true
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
        exit $child.ExitCode
    } finally {
        if ($stream) { $stream.Dispose() }
        if ($child) { $child.Dispose() }
    }
}

function Get-Wang {
    if ($env:WANG_EXE) {
        if (!(Test-Path -LiteralPath $env:WANG_EXE -PathType Leaf)) { throw "Invalid WANG_EXE: $env:WANG_EXE" }
        return (Get-Item -LiteralPath $env:WANG_EXE).FullName
    }
    $workflows = Join-Path $PSScriptRoot '../build/toolchain/workflows/wang.exe'
    if (Test-Path -LiteralPath $workflows -PathType Leaf) {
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
            $candidate = Join-Path $repo "target/$profile/wang.exe"
            if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                return (Get-Item -LiteralPath $candidate).FullName
            }
        }
    }
    throw 'wang.exe not found. Set WANG_EXE to the compiler executable.'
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

function Remove-BeRunCache([string]$Path) {
    $dir = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if (!$dir -or !$dir.PSIsContainer -or $dir.Name -cnotmatch '^run-[0-9a-f]{32}$' -or
        $dir.Parent.FullName -ne (Get-BeCacheRoot) -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        return $false
    }
    $marker = Join-Path $dir.FullName '.be-owner'
    if (![IO.File]::Exists($marker) -or ([IO.File]::GetAttributes($marker) -band [IO.FileAttributes]::ReparsePoint)) {
        return $false
    }
    try {
        # FileShare.None is held by the owning pwsh until its entire job exits.
        $lease = [IO.File]::Open($marker, 'Open', 'Read', 'None')
        try {
            if ($lease.Length -ne $dir.Name.Length) { return $false }
            $reader = [IO.StreamReader]::new($lease)
            if ($reader.ReadToEnd() -cne $dir.Name) { return $false }
        } finally { $lease.Dispose() }
        # Never recurse into a junction or symbolic link, even inside a marked run.
        if (Get-ChildItem -LiteralPath $dir.FullName -Force -Recurse -Attributes ReparsePoint -ErrorAction Stop |
            Select-Object -First 1) { return $false }
        Remove-Item -LiteralPath $dir.FullName -Recurse -Force -ErrorAction Stop
        return $true
    } catch [IO.IOException] { return $false }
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
        [string]$ErrorFile
    )
    $ErrorActionPreference = 'Stop'
    if (!$IsWindows) { throw 'BlackEngine process guard requires Windows and pwsh 7.7+' }
    if ($InputFile) {
        $inputItem=Get-Item -LiteralPath $InputFile -ErrorAction Stop
        if ($inputItem -isnot [IO.FileInfo]) { throw "Expected a regular file: $InputFile" }
        $InputFile=$inputItem.FullName
    }
    $rootPath = Get-BeCacheRoot
    $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($rootPath))
    $slot = $null
    foreach ($i in 1..2) {
        # Exclusive handles are released even on forced termination of the host.
        try {
            $slot = [IO.File]::Open((Join-Path $rootPath "slot-$i"), 'OpenOrCreate', 'ReadWrite', 'None')
            break
        } catch [IO.IOException] {}
    }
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

        $info = [Diagnostics.ProcessStartInfo]::new((Join-Path $PSHOME 'pwsh.exe'))
        foreach ($arg in '-NoProfile', '-NonInteractive', '-File', "$PSScriptRoot/guard.ps1", '-RunChild') {
            $info.ArgumentList.Add($arg)
        }
        $info.KillOnParentExit = $true
        $info.WorkingDirectory = $PWD.Path
        $info.Environment['BE_CHILD_REQUEST'] = ConvertTo-Json -Compress -InputObject @{
            exe = $FilePath; argv = $ArgumentList; timeout = $TimeoutSeconds; inputFile = $InputFile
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
