#requires -Version 7.7
# pwsh -NoProfile -File ./scripts/test-cache-lease.ps1
# All test data, including the guard's isolated cache root, live in a new lease.
$ErrorActionPreference = 'Stop'
if (!$IsWindows) { throw 'The guard lease regression requires Windows.' }
. "$PSScriptRoot/guard.ps1"
$sandbox = New-BeRunCache
try {
    $scripts = New-Item -ItemType Directory -Path (Join-Path $sandbox.FullName 'scripts')
    Copy-Item -LiteralPath "$PSScriptRoot/guard.ps1" -Destination $scripts.FullName
    & {
        . (Join-Path $scripts.FullName 'guard.ps1')
        $root = Get-BeCacheRoot
        $expectedRoot = [IO.Path]::Combine($sandbox.FullName,'.wang-tmp','be-guard')
        if ($root -cne $expectedRoot) { throw 'Cache test sandbox isolation failed.' }

        function Assert-BeFixtureMarker([string]$RunPath) {
            $marker = [IO.Path]::Combine($RunPath,'.be-owner')
            if ([IO.File]::ReadAllText($marker) -cne [IO.Path]::GetFileName($RunPath)) {
                throw "Fixture lost its ownership marker: $RunPath"
            }
        }
        function Assert-BeFixtureReclaimed([string]$RunPath) {
            if (!(Remove-BeRunCache $RunPath) -or [IO.Directory]::Exists($RunPath)) {
                throw "Fixture was not reclaimed: $RunPath"
            }
        }
        function Remove-BeFixtureJunction([string]$Junction) {
            $full = [IO.Path]::GetFullPath($Junction)
            if (!$full.StartsWith($root + '\',[StringComparison]::OrdinalIgnoreCase)) {
                throw 'Junction fixture outside isolated root.'
            }
            if ([IO.Directory]::Exists($full)) {
                if (!([IO.File]::GetAttributes($full) -band [IO.FileAttributes]::ReparsePoint)) {
                    throw 'Expected a fixture junction.'
                }
                [IO.Directory]::Delete($full,$false)
            }
        }

        $run = New-BeRunCache
        try {
            $file = Join-Path $run.FullName 'payload.bin'
            [IO.File]::WriteAllText($file,'live')
            if ((Remove-BeRunCache $run.FullName) -or ![IO.File]::Exists($file)) {
                throw 'Run with a live owner was modified.'
            }
        } finally { $run.Lease.Dispose() }
        Assert-BeFixtureMarker $run.FullName
        Assert-BeFixtureReclaimed $run.FullName
        'ok active owner excluded and released owner reclaimed'

        $run = New-BeRunCache
        $run.Lease.Dispose()
        $inner = [IO.Directory]::CreateDirectory([IO.Path]::Combine($run.FullName,'nested','bin'))
        $file = Join-Path $inner.FullName 'held.bin'
        $locked = [IO.File]::Open($file,'CreateNew','ReadWrite','None')
        try {
            $readonly = Join-Path $run.FullName 'readonly.txt'
            [IO.File]::WriteAllText($readonly,'payload')
            [IO.File]::SetAttributes($readonly,[IO.FileAttributes]::ReadOnly)
            foreach ($attempt in 1..2) {
                if ((Remove-BeRunCache $run.FullName) -or ![IO.File]::Exists($file)) {
                    throw "Locked descendant was removed on attempt $attempt."
                }
                Assert-BeFixtureMarker $run.FullName
            }
        } finally { $locked.Dispose() }
        Assert-BeFixtureReclaimed $run.FullName
        'ok locked descendant retains the top-level marker across retries'

        $run = New-BeRunCache
        $run.Lease.Dispose()
        $cwd = [Environment]::CurrentDirectory
        try {
            # SetCurrentDirectory holds a Windows directory handle without
            # FILE_SHARE_DELETE. Restore the process directory before retrying.
            [Environment]::CurrentDirectory = $run.FullName
            if (Remove-BeRunCache $run.FullName) { throw 'Busy directory was removed.' }
            Assert-BeFixtureMarker $run.FullName
        } finally { [Environment]::CurrentDirectory = $cwd }
        Assert-BeFixtureReclaimed $run.FullName
        if ([IO.Directory]::GetFiles($root,'.be-release-*').Length) { throw 'Release marker leaked.' }
        'ok busy root retains its original marker'

        $run = New-BeRunCache
        $run.Lease.Dispose()
        $name = [IO.Path]::GetFileName($run.FullName)
        Push-Location -LiteralPath $root
        try {
            if ((Remove-BeRunCache $name) -or (Remove-BeRunCache "$root\..\be-guard\$name") -or
                (Remove-BeRunCache $sandbox.FullName) -or (Remove-BeRunCache $root)) {
                throw 'Cache boundary check accepted a foreign or noncanonical directory.'
            }
        } finally { Pop-Location }
        Assert-BeFixtureMarker $run.FullName
        Assert-BeFixtureReclaimed $run.FullName

        $foreign = New-Item -ItemType Directory -Path (Join-Path $root ('run-' + [guid]::NewGuid().ToString('N')))
        if ((Remove-BeRunCache $foreign.FullName) -or ![IO.Directory]::Exists($foreign.FullName)) {
            throw 'Directory without an owner was removed.'
        }
        $wrong = New-BeRunCache
        $wrong.Lease.Dispose()
        $marker = Join-Path $wrong.FullName '.be-owner'
        [IO.File]::WriteAllText($marker,$foreign.Name)
        if ((Remove-BeRunCache $wrong.FullName) -or [IO.File]::ReadAllText($marker) -cne $foreign.Name) {
            throw 'Mismatched marker was modified.'
        }
        'ok boundary, missing marker and mismatched marker rejected'

        $run = New-BeRunCache
        $run.Lease.Dispose()
        $target = New-Item -ItemType Directory -Path (Join-Path $sandbox.FullName 'protected')
        $sentinel = Join-Path $target.FullName 'untouched.txt'
        [IO.File]::WriteAllText($sentinel,'protected')
        $payload = Join-Path $run.FullName 'leave-before-preflight'
        [IO.File]::WriteAllText($payload,'payload')
        $branch = New-Item -ItemType Directory -Path (Join-Path $run.FullName 'child')
        $nestedLink = Join-Path $branch.FullName 'outside'
        $rootLink = Join-Path $root ('run-' + [guid]::NewGuid().ToString('N'))
        try {
            New-Item -ItemType Junction -Path $nestedLink -Target $target.FullName | Out-Null
            New-Item -ItemType Junction -Path $rootLink -Target $run.FullName | Out-Null
            if ((Remove-BeRunCache $rootLink) -or (Remove-BeRunCache $run.FullName)) {
                throw 'A junction was accepted.'
            }
            if (![IO.File]::Exists($payload) -or [IO.File]::ReadAllText($sentinel) -cne 'protected') {
                throw 'Preflight changed payload or followed a junction.'
            }
            Assert-BeFixtureMarker $run.FullName
        } finally {
            Remove-BeFixtureJunction $rootLink
            Remove-BeFixtureJunction $nestedLink
        }
        Assert-BeFixtureReclaimed $run.FullName
        'ok top-level and nested junctions rejected before mutation'

        $run = New-BeRunCache
        $run.Lease.Dispose()
        $source = Join-Path $run.FullName 'object'
        $clone = Join-Path $run.FullName 'clone'
        [IO.File]::WriteAllText($source,'git object')
        [void][IO.File]::CreateHardLink($clone,$source)
        [IO.File]::SetAttributes($source,[IO.FileAttributes]::ReadOnly)
        Assert-BeFixtureReclaimed $run.FullName

        $run = New-BeRunCache
        $run.Lease.Dispose()
        $inside = Join-Path $run.FullName 'same-name'
        [void][IO.File]::CreateHardLink($inside,$sentinel)
        [IO.File]::SetAttributes($sentinel,[IO.FileAttributes]::ReadOnly)
        try {
            if ((Remove-BeRunCache $run.FullName) -or ![IO.File]::Exists($inside) -or
                !([IO.File]::GetAttributes($sentinel) -band [IO.FileAttributes]::ReadOnly) -or
                [IO.File]::ReadAllText($sentinel) -cne 'protected') { throw 'External hard link was modified.' }
            Assert-BeFixtureMarker $run.FullName
        } finally { [IO.File]::SetAttributes($sentinel,[IO.FileAttributes]::Normal) }
        Assert-BeFixtureReclaimed $run.FullName
        'ok read-only links within a lease reclaimed and external link attributes protected'
    }
} finally { Close-BeRunCache $sandbox }
