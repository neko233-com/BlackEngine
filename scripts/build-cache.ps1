#requires -Version 7.5
# Content-addressed native incremental build cache for Wang build-bin.
# Safe by construction:
#   - key covers compiler binary, host/target, flags, wang.toml/lock and every
#     local module. Locked or ownership-checked builds query the exact entry;
#   - cached executable is re-hashed before reuse and never trusted on size alone;
#   - compile happens in a private stage dir and publishes atomically;
#   - no historical backups: stale keys are pruned by a small bounded LRU.

function Get-BeSha256File([string]$Path, $Hasher = $null) {
    $own = $null
    $sha = $Hasher
    if (!$sha) { $own = [Security.Cryptography.SHA256]::Create(); $sha = $own }
    try {
        $info = [IO.FileInfo]::new($Path)
        if ($info.Length -le 4194304) {
            return [Convert]::ToHexString($sha.ComputeHash([IO.File]::ReadAllBytes($Path))).ToLowerInvariant()
        }
        $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
        try {
            return [Convert]::ToHexString($sha.ComputeHash($stream)).ToLowerInvariant()
        } finally { $stream.Dispose() }
    } finally { if ($own) { $own.Dispose() } }
}

function Get-BeSha256Text([string]$Text) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        return [Convert]::ToHexString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text))).ToLowerInvariant()
    } finally { $sha.Dispose() }
}

function Resolve-BeRegularFile([string]$Path, [string]$Base) {
    if (!$Path) { return $null }
    $full = if ([IO.Path]::IsPathRooted($Path)) { [IO.Path]::GetFullPath($Path) } else { [IO.Path]::GetFullPath($Path, $Base) }
    if (![IO.File]::Exists($full)) { return $null }
    if (([IO.File]::GetAttributes($full) -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw "Refusing linked build input: $full" }
    return $full
}

function Get-BePackageGraphModules {
    param([string]$Wang, [string]$EntryPath, [string]$Root, [int]$TimeoutSeconds = 60)
    $entryRel = [IO.Path]::GetRelativePath($Root, $EntryPath).Replace('\','/')
    $psi = [Diagnostics.ProcessStartInfo]::new($Wang)
    foreach ($arg in @('package-graph', $entryRel)) { $psi.ArgumentList.Add($arg) }
    $psi.WorkingDirectory = $Root
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
    $child = [Diagnostics.Process]::Start($psi)
    $outTask = $child.StandardOutput.ReadToEndAsync()
    $errTask = $child.StandardError.ReadToEndAsync()
    if (!$child.WaitForExit($TimeoutSeconds * 1000)) {
        try { $child.Kill($true) } catch {}
        return $null
    }
    $outText = $outTask.GetAwaiter().GetResult()
    $errText = $errTask.GetAwaiter().GetResult()
    $exitCode = $child.ExitCode
    $child.Dispose()
    if ($exitCode -ne 0 -or !$outText.Trim()) { return $null }
    try { $graph = $outText | ConvertFrom-Json -Depth 20 -ErrorAction Stop } catch { return $null }
    if ($graph.format -cne 'wang-package-graph/1' -or !$graph.ok -or !$graph.graph.modules) { return $null }
    $files = [Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
    foreach ($module in $graph.graph.modules) {
        $file = [string]$module.file
        if (!$file) { continue }
        $full = [IO.Path]::GetFullPath($file, $Root)
        if ([IO.File]::Exists($full)) { [void]$files.Add($full) }
    }
    [void]$files.Add($EntryPath)
    return @($files)
}

function Get-BeBuildKeyParts {
    param(
        [Parameter(Mandatory)][string]$Wang,
        [Parameter(Mandatory)][string]$EntryPath,
        [Parameter(Mandatory)][string]$Root,
        [string[]]$ExtraArgs = @(),
        [string]$ArtifactName = ''
    )
    $parts = [Collections.Generic.List[string]]::new()
    $parts.Add('be-build-cache-v1')
    $parts.Add('compiler=' + (Get-BeSha256File $Wang))
    $parts.Add('platform=' + [Runtime.InteropServices.RuntimeInformation]::OSDescription + '|' + [Runtime.InteropServices.RuntimeInformation]::OSArchitecture + '|' + [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture)
    $parts.Add('root=' + $Root)
    $parts.Add('entry=' + [IO.Path]::GetRelativePath($Root, $EntryPath).Replace('\','/'))
    if ($ArtifactName) { $parts.Add('artifact=' + $ArtifactName) }
    foreach ($arg in $ExtraArgs) { $parts.Add('arg=' + [string]$arg) }
    foreach ($envName in @('TARGET_CC','CC','CFLAGS','WANG_TARGET','WANG_FEATURES')) {
        $val = [Environment]::GetEnvironmentVariable($envName)
        if ($val) { $parts.Add("env:$envName=$val") }
    }
    foreach ($cfg in @('wang.toml','wang.lock')) {
        $path = Join-Path $Root $cfg
        if ([IO.File]::Exists($path)) { $parts.Add('cfg=' + $cfg + ':' + (Get-BeSha256File $path)) }
    }
    return [pscustomobject]@{ Parts = [string[]]$parts.ToArray(); BaseKey = (Get-BeSha256Text ($parts -join "`n")) }
}

function Get-BeIncrementalBuildInfo {
    param(
        [Parameter(Mandatory)][string]$Wang,
        [Parameter(Mandatory)][string]$EntryPath,
        [Parameter(Mandatory)][string]$Root,
        [string[]]$ExtraArgs = @(),
        [string]$ArtifactName = ''
    )
    $common = Get-BeBuildKeyParts -Wang $Wang -EntryPath $EntryPath -Root $Root -ExtraArgs $ExtraArgs -ArtifactName $ArtifactName
    $graphModules = Get-BePackageGraphModules -Wang $Wang -EntryPath $EntryPath -Root $Root
    if (!$graphModules) { return $null }
    $parts = [Collections.Generic.List[string]]::new()
    foreach ($p in $common.Parts) { $parts.Add($p) }
    $modules = [Collections.Generic.List[object]]::new()
    foreach ($file in $graphModules) {
        if (![IO.File]::Exists($file)) { return $null }
        $rel = [IO.Path]::GetRelativePath($Root, $file).Replace('\','/')
        $sha = Get-BeSha256File $file
        $parts.Add('module=' + $rel + ':' + $sha)
        $modules.Add([pscustomobject]@{ path = $rel; sha = $sha })
    }
    return [pscustomobject]@{
        Key = (Get-BeSha256Text ($parts -join "`n")); BaseKey = $common.BaseKey
        Parts = [string[]]$parts.ToArray(); Modules = $modules.ToArray()
    }
}

# For a multi-entry project the manifest default is not necessarily the
# program being built. Keep all inputs relative to the caller's workspace
# except the explicitly verified GUI, and hash missing manifests as well.
function Get-BeEntryInputHash([string]$Root,[string]$Gui,[string]$Name,$Hasher=$null) {
    if (!$Name -or $Name -cmatch '(?:[\\\x00-\x1f:]|^/|//|(?:^|/)\.\.?(?:/|$))') { return $null }
    if ($Name.StartsWith('@gui/',[StringComparison]::Ordinal)) {
        if (!$Gui -or $Name -cnotmatch '^@gui/(src/.+\.wang|wang\.toml)$') { return $null }
        $Root=$Gui
        $Name=$Name.Substring(5)
    }
    $meta=$Name -cmatch '(?:^|/)wang\.(toml|lock)$'
    if (!$meta -and !$Name.EndsWith('.wang',[StringComparison]::Ordinal)) { return $null }
    $file=$Root
    foreach ($part in $Name.Split('/')) {
        $file=[IO.Path]::Combine($file,$part)
        if (![IO.Path]::Exists($file)) {
            if ($meta -and $file -ceq [IO.Path]::GetFullPath($Name,$Root) -and ![IO.FileInfo]::new($file).LinkTarget) {
                return 'absent'
            }
            return $null
        }
        if ([IO.File]::GetAttributes($file) -band [IO.FileAttributes]::ReparsePoint) { return $null }
    }
    if (![IO.File]::Exists($file)) { return $null }
    return Get-BeSha256File $file $Hasher
}

function Get-BeEntryBuildInfo([string]$Wang,[string]$EntryPath,[string]$Root,[string]$Gui,$Common,[int]$Wait) {
    $report=Invoke-BeProcess $Wang @('symbols',$EntryPath,'--json') 60 -SlotWaitSeconds $Wait |
        ConvertFrom-Json -AsHashtable -Depth 90 -DateKind String
    if ($report.format -cne 'wang-symbols/1' -or !$report.ok -or !$report.modules) { return $null }
    $names=[Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
    $dirs=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($module in $report.modules) {
        $file=[string]$module.file
        if ($file -cmatch '^<wang-stdlib>/[\w/.-]+\.wang$') { continue }
        if (![IO.Path]::IsPathFullyQualified($file)) { return $null }
        if ($Gui) {
            $rel=[IO.Path]::GetRelativePath($Gui,$file).Replace('\','/')
            if ($rel.StartsWith('src/',[StringComparison]::Ordinal)) {
                [void]$names.Add('@gui/wang.toml')
                [void]$names.Add('@gui/'+$rel)
                continue
            }
        }
        $name=[IO.Path]::GetRelativePath($Root,$file).Replace('\','/')
        if ($name.StartsWith('../') -or $name.StartsWith('@gui/') -or [IO.Path]::IsPathRooted($name)) { return $null }
        [void]$names.Add($name)
        $prefix=$name.Substring(0,$name.LastIndexOf('/')+1)
        while ($dirs.Add($prefix)) {
            [void]$names.Add($prefix+'wang.toml')
            [void]$names.Add($prefix+'wang.lock')
            if (!$prefix) { break }
            $prefix=$prefix.Substring(0,$prefix.LastIndexOf('/',$prefix.Length-2)+1)
        }
    }
    if (!$names.Contains([IO.Path]::GetRelativePath($Root,$EntryPath).Replace('\','/'))) { return $null }
    $parts=[Collections.Generic.List[string]]::new()
    $parts.AddRange([string[]]$Common.Parts)
    $modules=[Collections.Generic.List[object]]::new()
    foreach ($name in $names) {
        $sha=Get-BeEntryInputHash $Root $Gui $name
        if (!$sha) { return $null }
        $parts.Add('module='+$name+':'+$sha)
        $modules.Add([pscustomobject]@{path=$name;sha=$sha})
    }
    return [pscustomobject]@{Key=(Get-BeSha256Text ($parts -join "`n"));BaseKey=$Common.BaseKey;Modules=$modules.ToArray()}
}

function Get-BeIndexedBuildKey {
    param([string]$CacheRoot, [string]$BaseKey, [string[]]$CommonParts, [string]$Root,
          [switch]$ExactEntry, [string]$GuiRoot='')
    $path = Join-Path $CacheRoot "index/$BaseKey.idx"
    if (![IO.File]::Exists($path)) { return $null }
    try {
        Test-BeCachePath (Join-Path $CacheRoot 'index')
        $lines = [IO.File]::ReadAllLines($path)
        if ($lines.Length -lt 4 -or $lines[0] -cne 'be-build-index-v2' -or $lines[1] -cne $BaseKey -or !$lines[2]) { return $null }
        $expectedKey = $lines[2]
        $rootPrefix = $Root.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
        $parts = [Collections.Generic.List[string]]::new()
        foreach ($p in $CommonParts) { $parts.Add($p) }
        $hasher = [Security.Cryptography.SHA256]::Create()
        try {
            for ($i = 3; $i -lt $lines.Length; $i++) {
                $line = $lines[$i]
                $tab = $line.IndexOf("`t")
                if ($tab -le 0) { return $null }
                $rel = $line.Substring(0, $tab)
                $want = $line.Substring($tab + 1)
                if ($ExactEntry) {
                    $sha=Get-BeEntryInputHash $Root $GuiRoot $rel $hasher
                    if (!$sha) { return $null }
                } else {
                    if ([IO.Path]::IsPathRooted($rel)) { return $null }
                    $full = [IO.Path]::GetFullPath($rel, $Root)
                    if (!$full.StartsWith($rootPrefix, [StringComparison]::Ordinal)) { return $null }
                    if (![IO.File]::Exists($full)) { return $null }
                    $sha = Get-BeSha256File $full $hasher
                }
                if ($sha -cne $want) { return $null }
                $parts.Add('module=' + $rel + ':' + $sha)
            }
        } finally { $hasher.Dispose() }
        $key = Get-BeSha256Text ($parts -join "`n")
        if ($key -cne $expectedKey) { return $null }
        return $key
    } catch { return $null }
}

function Save-BeBuildIndex([string]$CacheRoot, $Info) {
    if (!$Info -or !$Info.Key -or !$Info.Modules) { return }
    try {
        $dir = Join-Path $CacheRoot 'index'
        if (Test-Path -LiteralPath $dir) { Test-BeCachePath $dir }
        [void][IO.Directory]::CreateDirectory($dir)
        $path = Join-Path $dir "$($Info.BaseKey).idx"
        $lines = [Collections.Generic.List[string]]::new()
        $lines.Add('be-build-index-v2'); $lines.Add($Info.BaseKey); $lines.Add($Info.Key)
        foreach ($m in $Info.Modules) { $lines.Add([string]$m.path + "`t" + [string]$m.sha) }
        $tmp = $path + '.tmp-' + [Guid]::NewGuid().ToString('N')
        [IO.File]::WriteAllLines($tmp, $lines, [Text.UTF8Encoding]::new($false))
        [IO.File]::Move($tmp, $path, $true)
    } catch {}
}
function Test-BeCachePath([string]$Path) {
    if (![IO.Directory]::Exists($Path) -and ![IO.File]::Exists($Path)) { return }
    if (([IO.File]::GetAttributes($Path) -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw "Refusing linked build cache path: $Path" }
}

function Get-BeBuildCacheRoot([string]$Root, [string]$Override = '', [string]$Scope = '') {
    $baseOverride = ''
    if ($Override) {
        $baseOverride = [IO.Path]::GetFullPath($Override)
        Test-BeCachePath $baseOverride
        if (![IO.Directory]::Exists($baseOverride)) { [void][IO.Directory]::CreateDirectory($baseOverride) }
    }
    $cache = if ($Override) { $baseOverride } else { Join-Path $Root 'build/.be-build-cache' }
    if ($Scope) {
        if ($Scope -notmatch '^[A-Za-z0-9._-]+$') { throw "Invalid build cache scope: $Scope" }
        $cache = Join-Path $cache $Scope
    }
    $base = if ($Override) { $baseOverride } else { Join-Path $Root 'build' }
    foreach ($dir in @($base, $cache, (Join-Path $cache 'entries'), (Join-Path $cache 'locks'))) {
        if ([IO.Directory]::Exists($dir)) { Test-BeCachePath $dir }
        else { [void][IO.Directory]::CreateDirectory($dir) }
    }
    return $cache
}

function Read-BeBuildManifest([string]$Path) {
    try {
        if (![IO.File]::Exists($Path)) { return $null }
        $lines = [IO.File]::ReadAllLines($Path)
        if ($lines.Length -lt 5 -or $lines[0] -cne 'be-build-cache-v2') { return $null }
        $fields = @{}
        for ($i = 1; $i -lt $lines.Length; $i++) {
            $eq = $lines[$i].IndexOf('=')
            if ($eq -le 0) { return $null }
            $fields[$lines[$i].Substring(0, $eq)] = $lines[$i].Substring($eq + 1)
        }
        $bytes = [long]0
        if (!$fields.ContainsKey('bytes') -or !$fields.ContainsKey('sha256') -or !$fields.ContainsKey('exe')) { return $null }
        if (![long]::TryParse($fields['bytes'], [ref]$bytes) -or $bytes -le 0) { return $null }
        if ($fields['sha256'] -notmatch '^[0-9a-f]{64}$' -or !$fields['exe']) { return $null }
        return [pscustomobject]@{
            schema = 'be-build-cache-v2'; key = [string]$fields['key']; exe = [string]$fields['exe']
            sha256 = [string]$fields['sha256']; bytes = $bytes
        }
    } catch { return $null }
}

function Test-BeCachedBuild([string]$CacheRoot, [string]$Key, [string]$ExeName = '') {
    $entryDir = Join-Path $CacheRoot "entries/$Key"
    if (![IO.Directory]::Exists($entryDir)) { return $null }
    Test-BeCachePath $entryDir
    $manifest = Read-BeBuildManifest (Join-Path $entryDir 'manifest.tsv')
    if (!$manifest -or !$manifest.key) { return $null }
    if ($manifest.exe -notmatch '^[A-Za-z0-9._-]+$') { return $null }
    if ($ExeName -and $manifest.exe -cne $ExeName) { return $null }
    $exePath = Join-Path $entryDir $manifest.exe
    if (![IO.File]::Exists($exePath)) { return $null }
    $info = [IO.FileInfo]::new($exePath)
    if (($info.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0 -or $info.Length -ne $manifest.bytes) { return $null }
    $sha = Get-BeSha256File $exePath
    if ($sha -cne $manifest.sha256) { return $null }
    return [pscustomobject]@{ Exe = $exePath; ExeName = $manifest.exe; Sha256 = $sha; Bytes = $info.Length; Manifest = $manifest }
}

function Publish-BeBuildFile([string]$Source, [string]$Destination) {
    $dir = [IO.Path]::GetDirectoryName($Destination)
    if (![IO.Directory]::Exists($dir)) { [void][IO.Directory]::CreateDirectory($dir) }
    $existing = $null
    if ([IO.File]::Exists($Destination)) {
        $existing = [IO.FileInfo]::new($Destination)
        if (($existing.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw "Refusing to overwrite linked build output: $Destination" }
        if ($existing.Length -eq ([IO.FileInfo]::new($Source)).Length -and (Get-BeSha256File $existing.FullName) -ceq (Get-BeSha256File $Source)) { return $Destination }
    }
    $tmp = Join-Path $dir ('.be-publish-' + [Guid]::NewGuid().ToString('N'))
    try {
        [IO.File]::Copy($Source, $tmp, $true)
        if (!$IsWindows) {
            try { [IO.File]::SetUnixFileMode($tmp, [IO.UnixFileMode]'UserRead,UserWrite,UserExecute,GroupRead,GroupExecute,OtherRead,OtherExecute') } catch {}
        }
        [IO.File]::Move($tmp, $Destination, $true)
    } finally {
        if ([IO.File]::Exists($tmp)) { try { [IO.File]::Delete($tmp) } catch {} }
    }
    return $Destination
}

function Remove-BeBuildCacheEntry([string]$CacheRoot, [string]$Key) {
    $entryDir = Join-Path $CacheRoot "entries/$Key"
    if (![IO.Directory]::Exists($entryDir)) { return }
    Test-BeCachePath $entryDir
    try { [IO.Directory]::Delete($entryDir, $true) } catch {}
}

function Invoke-BeBuildCachePrune([string]$CacheRoot, [string]$KeepKey = '', [int]$MaxEntries = 48, [long]$MaxBytes = 1073741824) {
    $entriesDir = Join-Path $CacheRoot 'entries'
    if (!(Test-Path -LiteralPath $entriesDir -PathType Container)) { return }
    $rows = @()
    foreach ($dir in Get-ChildItem -LiteralPath $entriesDir -Directory -Force) {
        if ($dir.Name -cmatch '^[0-9a-f]{64}$') {
            $manifest = Read-BeBuildManifest (Join-Path $dir.FullName 'manifest.tsv')
            $bytes = if ($manifest) { [long]$manifest.bytes } else { 0 }
            $rows += [pscustomobject]@{ Name = $dir.Name; FullName = $dir.FullName; Bytes = $bytes; LastWriteUtc = $dir.LastWriteTimeUtc }
        } elseif (!$dir.Name.StartsWith('tmp-')) {
            try { Remove-Item -LiteralPath $dir.FullName -Recurse -Force } catch {}
        }
    }
    $keepRows = @($rows | Where-Object { $_.Name -ceq $KeepKey })
    $rest = @($rows | Where-Object { $_.Name -cne $KeepKey } | Sort-Object LastWriteUtc -Descending)
    $ordered = @($keepRows) + $rest
    [long]$sum = 0; [int]$kept = 0
    foreach ($row in $ordered) {
        if ($kept -ge $MaxEntries -or ($kept -gt 0 -and ($sum + $row.Bytes) -gt $MaxBytes)) {
            try { Remove-Item -LiteralPath $row.FullName -Recurse -Force } catch {}
            continue
        }
        $sum += $row.Bytes; $kept++
    }
    $cutoff = [DateTime]::UtcNow.AddHours(-24)
    foreach ($dir in Get-ChildItem -LiteralPath $CacheRoot -Directory -Force -Filter 'tmp-*') {
        if ($dir.LastWriteTimeUtc -lt $cutoff) { try { Remove-Item -LiteralPath $dir.FullName -Recurse -Force } catch {} }
    }
    # Index files are tiny; drop entries whose cache artifact is gone and cap stale history.
    $indexDir = Join-Path $CacheRoot 'index'
    if (Test-Path -LiteralPath $indexDir -PathType Container) {
        $live = @{}
        foreach ($d in Get-ChildItem -LiteralPath $entriesDir -Directory -Force) { $live[$d.Name] = $true }
        $idxRows = @()
        foreach ($f in Get-ChildItem -LiteralPath $indexDir -File -Force) {
            if ($f.Name -like '*.tmp-*') { try { [IO.File]::Delete($f.FullName) } catch {}; continue }
            $keep = $false
            if ($f.Extension -ceq '.idx') {
                try { $ls = [IO.File]::ReadAllLines($f.FullName); $keep = $ls.Length -ge 3 -and $ls[0] -ceq 'be-build-index-v2' -and $live.ContainsKey([string]$ls[2]) } catch {}
            }
            if ($keep) { $idxRows += $f } else { try { [IO.File]::Delete($f.FullName) } catch {} }
        }
        if ($idxRows.Count -gt $MaxEntries) {
            $idxRows | Sort-Object LastWriteTimeUtc -Descending | Select-Object -Skip $MaxEntries | ForEach-Object { try { [IO.File]::Delete($_.FullName) } catch {} }
        }
    }
    $lockDir = Join-Path $CacheRoot 'locks'
    if (Test-Path -LiteralPath $lockDir -PathType Container) {
        foreach ($f in Get-ChildItem -LiteralPath $lockDir -File -Force -Filter '*.lock') {
            if ($f.LastWriteTimeUtc -lt [DateTime]::UtcNow.AddDays(-7)) { try { [IO.File]::Delete($f.FullName) } catch {} }
        }
    }
}

function Invoke-BeBuildBin {
    param(
        [Parameter(Mandatory)][string]$Wang,
        [Parameter(Mandatory)][string]$Entry,
        [Parameter(Mandatory)][string]$OutDir,
        [string[]]$ExtraArgs = @(),
        [ValidateRange(1, 86400)][int]$TimeoutSeconds = 600,
        [ValidateRange(0, 30)][int]$SlotWaitSeconds = 0,
        [string]$ArtifactName = '',
        [string]$Root = '',
        [string]$CacheRoot = '',
        [string]$CacheScope = '',
        [switch]$Force,
        [switch]$NoCache,
        [switch]$LockedGui,
        [switch]$RequireOwnership
    )
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $projectRoot = if ($Root) { [IO.Path]::GetFullPath($Root) } else { [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')) }
    $entryPath = Resolve-BeRegularFile $Entry $PWD.Path
    if (!$entryPath) { $entryPath = Resolve-BeRegularFile $Entry $projectRoot }
    if (!$entryPath) { throw "Build entry not found: $Entry" }
    $outAbs = if ([IO.Path]::IsPathRooted($OutDir)) { [IO.Path]::GetFullPath($OutDir) } else { [IO.Path]::GetFullPath($OutDir, $PWD.Path) }
    if ($ArtifactName -and $ArtifactName -notmatch '^[A-Za-z0-9._-]+$') { throw "Invalid build artifact name: $ArtifactName" }
    $exeName = ''
    $overrideCacheRoot = $CacheRoot
    $cacheRoot = $null
    $key = $null
    $guiRoot=''
    $exactEntry=$LockedGui -or $RequireOwnership
    $bypass=if ($NoCache) { 'disabled' } else { '' }
    if ($LockedGui) {
        $entryRel=[IO.Path]::GetRelativePath($PWD.Path,$entryPath).Replace('\','/')
        $bound=[IO.Path]::GetRelativePath($projectRoot,$PWD.Path).Replace('\','/')
        if ($entryRel.StartsWith('../') -or [IO.Path]::IsPathRooted($entryRel) -or
            $bound.StartsWith('../') -or $bound -ceq '..' -or [IO.Path]::IsPathRooted($bound) -or
            !(Resolve-BeRegularFile 'wang.toml' $PWD.Path) -or !(Resolve-BeRegularFile 'wang.lock' $PWD.Path)) {
            throw 'LockedGui requires the consuming project as the working directory'
        }
        . "$PSScriptRoot/../tools/resolve-gui.ps1"
        $guiRoot=Get-BeGuiRoot -Editor $PWD.Path
    }
    $graphMs = 0; $keyMs = 0; $compileMs = 0; $publishMs = 0
    if (!$NoCache) {
        $t0 = [Diagnostics.Stopwatch]::StartNew()
        $scope = if ($CacheScope) { $CacheScope } elseif ($env:BE_BUILD_CACHE_SCOPE) { $env:BE_BUILD_CACHE_SCOPE } else { '' }
        $cacheRoot = Get-BeBuildCacheRoot $projectRoot $overrideCacheRoot $scope
        $common = Get-BeBuildKeyParts -Wang $Wang -EntryPath $entryPath -Root $projectRoot -ExtraArgs $ExtraArgs -ArtifactName $ArtifactName
        if ($exactEntry) {
            $common.Parts+=@('exact-entry-v1','cwd='+$PWD.Path,'gui='+$guiRoot,'ownership='+[bool]$RequireOwnership)
            $common.BaseKey=Get-BeSha256Text ($common.Parts -join "`n")
        }
        $key = Get-BeIndexedBuildKey -CacheRoot $cacheRoot -BaseKey $common.BaseKey -CommonParts $common.Parts -Root $projectRoot -ExactEntry:$exactEntry -GuiRoot $guiRoot
        if (!$key) {
            if ($exactEntry) {
                $info=Get-BeEntryBuildInfo $Wang $entryPath $projectRoot $guiRoot $common $SlotWaitSeconds
                if (!$info) { $bypass='unresolved-native-inputs' }
            } else {
                $info = Get-BeIncrementalBuildInfo -Wang $Wang -EntryPath $entryPath -Root $projectRoot -ExtraArgs $ExtraArgs -ArtifactName $ArtifactName
            }
            if ($info) {
                $key = $info.Key
                Save-BeBuildIndex -CacheRoot $cacheRoot -Info $info
            }
        }
        $t0.Stop(); $keyMs = [int]$t0.ElapsedMilliseconds
    }
    $lock = $null
    $lockPath = $null
    try {
        if ($key) {
            $lockPath = Join-Path $cacheRoot "locks/$key.lock"
            Test-BeCachePath (Join-Path $cacheRoot 'locks')
            $lockTimer = [Diagnostics.Stopwatch]::StartNew()
            while ($true) {
                try {
                    $lock = [IO.File]::Open($lockPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
                    break
                } catch [IO.IOException] {
                    if ($lockTimer.Elapsed.TotalSeconds -ge 300) { throw "Timed out waiting for build cache lock: $key" }
                    Start-Sleep -Milliseconds 100
                }
            }
            if (!$Force) {
                $t1 = [Diagnostics.Stopwatch]::StartNew()
                $cached = Test-BeCachedBuild -CacheRoot $cacheRoot -Key $key
                $t1.Stop(); $publishMs = [int]$t1.ElapsedMilliseconds
                if ($cached) {
                    $exeName = $cached.ExeName
                    $t2 = [Diagnostics.Stopwatch]::StartNew()
                    $dest = Publish-BeBuildFile $cached.Exe (Join-Path $outAbs $exeName)
                    $t2.Stop(); $publishMs += [int]$t2.ElapsedMilliseconds
                    $sw.Stop()
                    return [pscustomobject]@{
                        Cached = $true; Exe = [IO.FileInfo]::new($dest); Key = $key; CacheBypass = ''
                        ElapsedMs = [int]$sw.ElapsedMilliseconds; KeyMs = $keyMs; CompileMs = 0; PublishMs = $publishMs
                        Bytes = $cached.Bytes; Sha256 = $cached.Sha256; Lines = @()
                    }
                } else {
                    # Corrupt/partial entry is discarded, never used as a fallback.
                    Remove-BeBuildCacheEntry -CacheRoot $cacheRoot -Key $key
                }
            }
        }
        if ($RequireOwnership) {
            $diagnostics=[Collections.Generic.List[string]]::new()
            try {
                Invoke-BeProcess $Wang @('check',$entryPath,'--ownership') $TimeoutSeconds -SlotWaitSeconds $SlotWaitSeconds |
                    ForEach-Object { if ($diagnostics.Count -lt 24) { $diagnostics.Add([string]$_) } }
            } catch {
                throw ($_.Exception.Message+"`n"+($diagnostics -join "`n"))
            }
        }
        # Compile into a private stage, then atomically publish to cache and caller output.
        $stageRoot = if ($cacheRoot) { Join-Path $cacheRoot ('tmp-' + [Guid]::NewGuid().ToString('N')) } else { Join-Path $outAbs ('.be-stage-' + [Guid]::NewGuid().ToString('N')) }
        $stageOut = Join-Path $stageRoot 'out'
        [void][IO.Directory]::CreateDirectory($stageOut)
        $args = @('build-bin', $entryPath) + $ExtraArgs + @('-o', $stageOut)
        $lines = [Collections.Generic.List[string]]::new()
        $tCompile = [Diagnostics.Stopwatch]::StartNew()
        try {
            Invoke-BeProcess -FilePath $Wang -ArgumentList $args -TimeoutSeconds $TimeoutSeconds -SlotWaitSeconds $SlotWaitSeconds | ForEach-Object {
                $lines.Add([string]$_)
            }
        } catch {
            if ($lines.Count) { $lines | ForEach-Object { Write-Host $_ } }
            throw
        }
        $tCompile.Stop(); $compileMs = [int]$tCompile.ElapsedMilliseconds
        if ($ArtifactName) {
            if (![IO.File]::Exists((Join-Path $stageOut $ArtifactName))) { throw "build-bin reported success but no $ArtifactName in $stageOut" }
            $built = [IO.FileInfo]::new((Join-Path $stageOut $ArtifactName))
        } else {
            $built = Get-BeBuiltExecutable $stageOut
            if (!$built) { throw "build-bin reported success but no executable in $stageOut" }
        }
        $exeName = $built.Name
        $sha = Get-BeSha256File $built.FullName
        $bytes = $built.Length
        if ($bytes -le 0) { throw 'build-bin produced an empty executable' }
        if ($key) {
            $tPub = [Diagnostics.Stopwatch]::StartNew()
            $entryDir = Join-Path $cacheRoot "entries/$key"
            if (Test-Path -LiteralPath $entryDir) { Remove-BeBuildCacheEntry -CacheRoot $cacheRoot -Key $key }
            [void][IO.Directory]::CreateDirectory($entryDir)
            $cacheExe = Join-Path $entryDir $exeName
            [IO.File]::Copy($built.FullName, $cacheExe, $true)
            $manifest = [Collections.Generic.List[string]]::new()
            $manifest.Add('be-build-cache-v2'); $manifest.Add('key=' + $key); $manifest.Add('exe=' + $exeName)
            $manifest.Add('sha256=' + $sha); $manifest.Add('bytes=' + $bytes)
            $manifest.Add('createdAt=' + [DateTime]::UtcNow.ToString('o'))
            $manifest.Add('compileMs=' + $compileMs)
            $manifest.Add('entry=' + [IO.Path]::GetRelativePath($projectRoot, $entryPath).Replace('\','/'))
            $manifestTmp = Join-Path $entryDir 'manifest.tsv.tmp'
            [IO.File]::WriteAllLines($manifestTmp, $manifest, [Text.UTF8Encoding]::new($false))
            [IO.File]::Move($manifestTmp, (Join-Path $entryDir 'manifest.tsv'), $true)
            $sourceForPublish = $cacheExe
            $tPub.Stop(); $publishMs = [int]$tPub.ElapsedMilliseconds
        } else {
            $sourceForPublish = $built.FullName
        }
        $tPub2 = [Diagnostics.Stopwatch]::StartNew()
        $dest = Publish-BeBuildFile $sourceForPublish (Join-Path $outAbs $exeName)
        $tPub2.Stop(); $publishMs += [int]$tPub2.ElapsedMilliseconds
        try { Remove-Item -LiteralPath $stageRoot -Recurse -Force -ErrorAction Stop } catch {}
        if ($key) { try { Invoke-BeBuildCachePrune -CacheRoot $cacheRoot -KeepKey $key | Out-Null } catch {} }
        $sw.Stop()
        return [pscustomobject]@{
            Cached = $false; Exe = [IO.FileInfo]::new($dest); Key = $key; CacheBypass = $bypass
            ElapsedMs = [int]$sw.ElapsedMilliseconds; KeyMs = $keyMs; CompileMs = $compileMs; PublishMs = $publishMs
            Bytes = $bytes; Sha256 = $sha; Lines = @($lines)
        }
    } finally {
        # Keep the lock file: on Unix unlinking while another process waits can
        # create a second inode and break mutual exclusion.
        if ($lock) { $lock.Dispose() }
    }
}
