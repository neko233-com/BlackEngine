#requires -Version 7.5
# Content-addressed native incremental build cache for Wang build-bin.
# Safe by construction:
#   - key covers compiler binary, host/target, flags, wang.toml/lock and every
#     local module reported by `wang symbols` for the requested entry. The
#     locked Editor has its own reviewed external path allowlist;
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

function Get-BeNativeInputHash([string]$Root,[string]$Name,$Hasher=$null,[string]$LockedGuiRoot='') {
    if ($Name.StartsWith('@gui/',[StringComparison]::Ordinal)) {
        if (!$LockedGuiRoot) {return $null}
        $file=Resolve-BeEditorInput $Root $LockedGuiRoot $Name
        if (!$file) {return $null}
        return Get-BeSha256File $file $Hasher
    }
    # Apply exactly the same rules to compiler output and a saved index.
    # Never follow a linked parent or resolve an input above the caller's root.
    if (!$Name -or $Name -cmatch '(?:[\\\x00-\x1f:]|^/|//|(?:^|/)\.\.?(?:/|$))') { return $null }
    $metadata=$Name -cmatch '(?:^|/)wang\.(?:toml|lock)$'
    if (!$metadata -and !$Name.EndsWith('.wang',[StringComparison]::Ordinal)) { return $null }
    $file=$Root
    foreach ($component in $Name.Split('/')) {
        $file=[IO.Path]::Combine($file,$component)
        if (![IO.Path]::Exists($file)) {
            if ($metadata -and $component -cin 'wang.toml','wang.lock' -and
                $file -ceq [IO.Path]::GetFullPath($Name,$Root) -and ![IO.FileInfo]::new($file).LinkTarget) {
                return 'absent'
            }
            return $null
        }
        if ([IO.File]::GetAttributes($file) -band [IO.FileAttributes]::ReparsePoint) { return $null }
    }
    if (![IO.File]::Exists($file)) {return $null}
    return Get-BeSha256File $file $Hasher
}

function Get-BeNativeInputNames {
    param([string]$Wang, [string]$EntryPath, [string]$Root, [int]$TimeoutSeconds = 60, [string]$LockedGuiRoot='', [switch]$StripEditor)
    # package-graph can select manifest.entry instead of the requested file,
    # and reports dependency files relative to per-package roots that may be
    # null. Ask the compiler which absolute modules this exact entry loaded.
    # Use the same cwd as build-bin, not the potentially wider cache boundary.
    $entry=[IO.Path]::GetRelativePath($Root,$EntryPath).Replace('\','/')
    if ($entry.StartsWith('../') -or [IO.Path]::IsPathRooted($entry)) {return $null}
    $symbolArgs=@('symbols',$EntryPath,'--json')
    if ($StripEditor) { $symbolArgs+='--strip-editor' }
    $report=Invoke-BeProcess $Wang $symbolArgs $TimeoutSeconds -SlotWaitSeconds 30 |
        ConvertFrom-Json -AsHashtable -Depth 90 -DateKind String
    if ($report.format -cne 'wang-symbols/1' -or !$report.ok -or !$report.modules) {return $null}
    $names=[Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
    $dirs=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($module in $report.modules) {
        $file=[string]$module.file
        if ($file -cmatch '^<wang-stdlib>/[\w/.-]+\.wang$') {continue}
        if (![IO.Path]::IsPathFullyQualified($file)) {return $null}
        if ($LockedGuiRoot) {
            $rel=[IO.Path]::GetRelativePath($LockedGuiRoot,$file).Replace('\','/')
            if ($rel.StartsWith('src/',[StringComparison]::Ordinal)) {
                $bound='@gui/'+$rel
                if ((Resolve-BeEditorInput $Root $LockedGuiRoot $bound) -cne $file) {return $null}
                [void]$names.Add('@gui/wang.toml')
                [void]$names.Add($bound)
                continue
            }
        }
        $name=[IO.Path]::GetRelativePath($Root,$file).Replace('\','/')
        if ($name.StartsWith('../') -or $name.StartsWith('@gui/') -or [IO.Path]::IsPathRooted($name)) {return $null}
        [void]$names.Add($name)
        # Remember absence too. Adding a closer manifest or newly generated
        # lock must force a fresh query even when all sources are unchanged.
        $prefix=$name.Substring(0,$name.LastIndexOf('/')+1)
        while ($dirs.Add($prefix)) {
            [void]$names.Add($prefix+'wang.toml')
            [void]$names.Add($prefix+'wang.lock')
            if (!$prefix) {break}
            $prefix=$prefix.Substring(0,$prefix.LastIndexOf('/',$prefix.Length-2)+1)
        }
    }
    if ($LockedGuiRoot -and !$names.Contains('@gui/src/gui.wang')) {return $null}
    if (!$names.Contains($entry)) {return $null}
    return @($names)
}

# Only the exact Spine2D Git selector can contribute external sources.
function Get-BeSpineCacheRoot {
    $homeDir=if($env:WANG_HOME){$env:WANG_HOME}else{"$HOME/.wang"}
    $key=[Text.Encoding]::UTF8.GetBytes('wang-git-selector-v2b')
    $url=[Text.Encoding]::UTF8.GetBytes('https://github.com/neko233-com/BlackEngine-Spine2D')
    $key+=[BitConverter]::GetBytes([uint64]$url.Length)+$url+[Text.Encoding]::UTF8.GetBytes('main')
    $slot='selector-v2-'+[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([byte[]]$key))
    return [IO.Path]::GetFullPath((Join-Path $homeDir "pkg/$slot"))
}

function Resolve-BeEditorInput([string]$Root,[string]$Gui,[string]$Name) {
    # Only reviewed engine, GUI and pinned Spine2D sources enter the index.
    if (!$Gui -or !$Name -or $Name -cmatch '(?:\\|[\x00-\x1f:]|//|(?:^|/)\.\.?(?:/|$))') { return $null }
    if ($Name -cmatch '^@gui/(src/[^/]+\.wang|wang\.toml)$') {
        $base=$Gui; $local=$Matches[1]
    } elseif ($Name -cmatch '^@spine2d/(src/(?:spine2d/|vendor/)?[A-Za-z0-9]+\.wang|wang\.toml)$') {
        $local=$Matches[1];$base=Get-BeSpineCacheRoot
        $inventory=Join-Path (Split-Path $Root) 'tools/source/spine2d.lock'
        if(![IO.File]::Exists($inventory) -or ![IO.Directory]::Exists($base) -or
           [IO.File]::GetAttributes($base) -band [IO.FileAttributes]::ReparsePoint){return $null}
        $record=@([IO.File]::ReadAllLines($inventory)|Where-Object {$_.EndsWith('  '+$local,[StringComparison]::Ordinal)})
        if($record.Count -ne 1){return $null}
    } elseif ($Name -cmatch '^@engine/((?:src|packages)/.+\.wang|packages/[^/]+/wang\.(?:toml|lock))$') {
        $base=[IO.Path]::GetDirectoryName($Root); $local=$Matches[1]
    } elseif ($Name -cmatch '^(src|tests)/.+\.wang$') {
        $base=$Root; $local=$Name
    } else { return $null }
    $path=$base
    foreach ($part in $local.Split('/')) {
        $path=Join-Path $path $part
        if (![IO.Path]::Exists($path) -or ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint)) { return $null }
    }
    if (![IO.File]::Exists($path)) { return $null }
    if($Name.StartsWith('@spine2d/') -and $record[0] -cne ((Get-BeSha256File $path)+'  '+$local)){return $null}
    return $path
}

function Get-BeEditorInputHash([string]$Root,[string]$Gui,[string]$Name,$Hasher=$null) {
    # Only a referenced engine package's own manifest or lock may be
    # absent. Keep the native index's component checks and absence marker.
    if ($Gui -and $Name -cmatch '\A@engine/(packages/[^/]+/wang\.(?:toml|lock))\z') {
        return Get-BeNativeInputHash ([IO.Path]::GetDirectoryName($Root)) $Matches[1] $Hasher
    }
    $path=Resolve-BeEditorInput $Root $Gui $Name
    if (!$path) {return $null}
    return Get-BeSha256File $path $Hasher
}

function Get-BeEditorBuildInfo([string]$Wang,[string]$Entry,[string]$Root,[string]$Gui,$Common,[string]$InputRoot=$Root,[string]$InputGui=$Gui) {
    # Query symbols in the build directory. Hash original inputs even when
    # the compiler uses an authenticated, private offline dependency tree.
    Push-Location -LiteralPath $Root
    try {
        $report=Invoke-BeProcess $Wang @('symbols',$Entry,'--json') 180 -SlotWaitSeconds 30 |
            ConvertFrom-Json -AsHashtable -Depth 90 -DateKind String
    } finally { Pop-Location }
    if ($report.format -cne 'wang-symbols/1' -or !$report.ok -or !$report.modules) { throw 'Incomplete Editor compiler module list' }
    $names=[Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
    [void]$names.Add('@gui/wang.toml')
    $engine=[IO.Path]::GetDirectoryName($Root)
    foreach($unit in $report.modules) {
        $file=[string]$unit.file
        if ($file -cmatch '^<wang-stdlib>/[\w/.-]+\.wang$') { continue }
        if (!$file) { throw 'Unidentified Editor module' }
        $path=[IO.Path]::GetFullPath($file,$Root)
        $name=[IO.Path]::GetRelativePath($Root,$path).Replace('\','/')
        if ($name.StartsWith('../') -or [IO.Path]::IsPathRooted($name)) {
            $dep=[IO.Path]::GetRelativePath($Gui,$path).Replace('\','/')
            if ($dep -cmatch '^src/') { $name='@gui/'+$dep }
            elseif ($path.StartsWith((Get-BeSpineCacheRoot)+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal)){
                $name='@spine2d/'+[IO.Path]::GetRelativePath((Get-BeSpineCacheRoot),$path).Replace('\','/')
                [void]$names.Add('@spine2d/wang.toml')
            }
            else { $name='@engine/'+[IO.Path]::GetRelativePath($engine,$path).Replace('\','/') }
        }
        if ((Resolve-BeEditorInput $Root $Gui $name) -cne $path) { throw "Unreviewed Editor source $file" }
        [void]$names.Add($name)
        if ($name -cmatch '^@engine/(packages/[^/]+)/') {
            $package=$Matches[1]
            [void]$names.Add("@engine/$package/wang.toml")
            [void]$names.Add("@engine/$package/wang.lock")
        }
    }
    if (!$names.Contains([IO.Path]::GetRelativePath($Root,$Entry).Replace('\','/'))) { throw 'No Editor entry in module report' }
    $parts=[Collections.Generic.List[string]]::new()
    $modules=[Collections.Generic.List[object]]::new()
    foreach ($p in $Common.Parts) { $parts.Add($p) }
    foreach ($name in $names) {
        $sha=Get-BeEditorInputHash $InputRoot $InputGui $name
        if (!$sha) { throw "Missing or linked Editor input $name" }
        $parts.Add("module=$name"+':'+$sha)
        $modules.Add([pscustomobject]@{path=$name;sha=$sha})
    }
    return [pscustomobject]@{Key=Get-BeSha256Text ($parts -join "`n");BaseKey=$Common.BaseKey;Modules=$modules.ToArray()}
}

function Get-BeBuildKeyParts {
    param(
        [Parameter(Mandatory)][string]$Wang,
        [Parameter(Mandatory)][string]$EntryPath,
        [Parameter(Mandatory)][string]$Root,
        [string[]]$ExtraArgs = @(),
        [string]$ArtifactName = '',
        [switch]$NativeInputs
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
    if ($NativeInputs) {
        # Previous package-graph indexes could silently omit dependencies.
        # The native index includes all manifest/lock checks, even at root.
        $parts.Add('native-entry-inputs-v2')
        $homePath=if ($env:WANG_HOME) {$env:WANG_HOME} else {Join-Path $HOME '.wang'}
        $parts.Add('wangHome='+[IO.Path]::GetFullPath($homePath,$PWD.Path))
        $parts.Add('cwd='+$PWD.Path)
    } else {
        foreach ($cfg in @('wang.toml','wang.lock')) {
            $path = Join-Path $Root $cfg
            if ([IO.File]::Exists($path)) { $parts.Add('cfg=' + $cfg + ':' + (Get-BeSha256File $path)) }
        }
    }
    return [pscustomobject]@{ Parts = [string[]]$parts.ToArray(); BaseKey = (Get-BeSha256Text ($parts -join "`n")) }
}

function Get-BeIncrementalBuildInfo {
    param(
        [Parameter(Mandatory)][string]$Wang,
        [Parameter(Mandatory)][string]$EntryPath,
        [Parameter(Mandatory)][string]$Root,
        [string[]]$ExtraArgs = @(),
        [string]$ArtifactName = '',
        $Common = $null,
        [string]$LockedGuiRoot = '',
        [string]$InputRoot = $Root,
        [string]$InputGui = $LockedGuiRoot
    )
    if (!$Common) {
        $Common = Get-BeBuildKeyParts -Wang $Wang -EntryPath $EntryPath -Root $Root -ExtraArgs $ExtraArgs -ArtifactName $ArtifactName -NativeInputs
    }
    # Match build-bin's projected module closure on Player builds. The
    # complete argument list is already part of the content-addressed key.
    $stripEditor=$Common.Parts -ccontains 'arg=--strip-editor'
    $names=Get-BeNativeInputNames $Wang $EntryPath $Root -LockedGuiRoot $LockedGuiRoot -StripEditor:$stripEditor
    if (!$names) {return $null}
    $parts = [Collections.Generic.List[string]]::new()
    foreach ($p in $common.Parts) { $parts.Add($p) }
    $modules = [Collections.Generic.List[object]]::new()
    foreach ($rel in $names) {
        $sha=Get-BeNativeInputHash $InputRoot $rel -LockedGuiRoot $InputGui
        if (!$sha) {return $null}
        $parts.Add('module=' + $rel + ':' + $sha)
        $modules.Add([pscustomobject]@{ path = $rel; sha = $sha })
    }
    return [pscustomobject]@{
        Key = (Get-BeSha256Text ($parts -join "`n")); BaseKey = $common.BaseKey
        Parts = [string[]]$parts.ToArray(); Modules = $modules.ToArray()
    }
}

function Get-BeIndexedBuildKey {
    param([string]$CacheRoot, [string]$BaseKey, [string[]]$CommonParts, [string]$Root, [string]$EditorGui='', [string]$LockedGuiRoot='')
    $path = Join-Path $CacheRoot "index/$BaseKey.idx"
    if (![IO.File]::Exists($path)) { return $null }
    try {
        Test-BeCachePath (Join-Path $CacheRoot 'index')
        $lines = [IO.File]::ReadAllLines($path)
        if ($lines.Length -lt 4 -or $lines[0] -cne 'be-build-index-v2' -or $lines[1] -cne $BaseKey -or !$lines[2]) { return $null }
        $expectedKey = $lines[2]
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
                if ([IO.Path]::IsPathRooted($rel)) { return $null }
                if ($EditorGui) {
                    $sha=Get-BeEditorInputHash $Root $EditorGui $rel $hasher
                    if (!$sha) { return $null }
                } else {
                    $sha=Get-BeNativeInputHash $Root $rel $hasher $LockedGuiRoot
                    if (!$sha) {return $null}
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
    if (!$manifest -or $manifest.key -cne $Key) { return $null }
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
        [switch]$LockedEditor,
        [switch]$LockedGui,
        [switch]$RequireOwnership,
        [switch]$Force,
        [switch]$NoCache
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
    $editorGui=''
    $lockedGuiRoot=''
    if ($LockedGui) {
        if ($LockedEditor) {throw 'Choose exactly one binding, LockedGui or LockedEditor'}
        $boundProject=$PWD.Path
        $localEntry=[IO.Path]::GetRelativePath($boundProject,$entryPath).Replace('\','/')
        $projectPath=[IO.Path]::GetRelativePath($projectRoot,$boundProject).Replace('\','/')
        if ($localEntry.StartsWith('../') -or [IO.Path]::IsPathRooted($localEntry) -or
            $projectPath.StartsWith('../') -or $projectPath -ceq '..' -or [IO.Path]::IsPathRooted($projectPath) -or
            !(Resolve-BeRegularFile 'wang.toml' $boundProject) -or !(Resolve-BeRegularFile 'wang.lock' $boundProject)) {
            throw 'LockedGui requires the consuming project as the working directory'
        }
        . "$PSScriptRoot/../tools/resolve-gui.ps1"
        $lockedGuiRoot=Get-BeGuiRoot -Editor $boundProject
    }
    if ($LockedEditor) {
        if ($projectRoot -cne [IO.Path]::GetFullPath("$PSScriptRoot/../editor")) {
            throw 'LockedEditor requires the BlackEngine editor project'
        }
        . "$PSScriptRoot/../tools/resolve-gui.ps1"
        $boundProject=$projectRoot
        $editorGui=Get-BeGuiRoot -Editor $projectRoot
    }
    $offlineGui=''
    if (($editorGui -or $lockedGuiRoot) -and $env:WANG_HOME -cmatch '[/\\]be-runtime-[a-f0-9]{64}-[a-f0-9]{32}[/\\]wang-home[/\\]?$') {
        . "$PSScriptRoot/../tools/bootstrap/overlay.ps1"
        $offlineGui=if ($editorGui) {$editorGui} else {$lockedGuiRoot}
    }
    if (!$overrideCacheRoot -and !$NoCache -and (Get-BeInstalledBundle)) {
        $overrideCacheRoot=Join-Path (Get-BeInstalledData) 'build-cache'
    }
    $overlay=$null
    $lock=$null
    $pushed=$false
    $stageRoot=$null
    try {
    $bypass=if ($NoCache) {'disabled'} else {''}
    $keyMs = 0; $compileMs = 0; $publishMs = 0
    if (!$NoCache) {
        $t0 = [Diagnostics.Stopwatch]::StartNew()
        $scope = if ($CacheScope) { $CacheScope } elseif ($env:BE_BUILD_CACHE_SCOPE) { $env:BE_BUILD_CACHE_SCOPE } else { '' }
        $cacheRoot = Get-BeBuildCacheRoot $projectRoot $overrideCacheRoot $scope
        $common = Get-BeBuildKeyParts -Wang $Wang -EntryPath $entryPath -Root $projectRoot -ExtraArgs $ExtraArgs -ArtifactName $ArtifactName -NativeInputs:(!$editorGui)
        # Fast path: dependency list from the last successful graph scan, verified
        # module-by-module by content hash. Any edit forces a fresh query.
        if ($editorGui) {
            $common.Parts+=@("locked-editor-v2=$editorGui")
            $common.BaseKey=Get-BeSha256Text ($common.Parts -join "`n")
        }
        if ($lockedGuiRoot) {
            $common.Parts+=@("locked-gui-v1=$lockedGuiRoot")
            $common.BaseKey=Get-BeSha256Text ($common.Parts -join "`n")
        }
        if ($RequireOwnership) {
            $common.Parts+=@('entry-check=ownership-v1')
            $common.BaseKey=Get-BeSha256Text ($common.Parts -join "`n")
        }
        if ($offlineGui) {
            $bindingHash=Get-BeSha256File "$PSScriptRoot/../tools/bootstrap/overlay.ps1"
            $common.Parts+=@("verified-gui-overlay-v1=$bindingHash")
            $common.BaseKey=Get-BeSha256Text ($common.Parts -join "`n")
        }
        $key = Get-BeIndexedBuildKey -CacheRoot $cacheRoot -BaseKey $common.BaseKey -CommonParts $common.Parts -Root $projectRoot -EditorGui $editorGui -LockedGuiRoot $lockedGuiRoot
        if (!$key) {
            if ($offlineGui) {
                $overlay=New-BeGuiOverlay -Root $projectRoot -Project $boundProject -Entry $entryPath -Gui $offlineGui
                Push-Location -LiteralPath $overlay.Project
                $pushed=$true
                if ($editorGui) {
                    $info=Get-BeEditorBuildInfo $Wang $overlay.Entry $overlay.Root $overlay.Gui $common -InputRoot $projectRoot -InputGui $editorGui
                } else {
                    $info=Get-BeIncrementalBuildInfo $Wang $overlay.Entry $overlay.Root -Common $common -LockedGuiRoot $overlay.Gui -InputRoot $projectRoot -InputGui $lockedGuiRoot
                }
                if (!$info) {throw 'Failed to resolve the verified offline build topology'}
                Assert-BeGuiOverlay $overlay
            } elseif ($editorGui) {
                $info=Get-BeEditorBuildInfo $Wang $entryPath $projectRoot $editorGui $common
            } else {
                try {
                    $info=Get-BeIncrementalBuildInfo $Wang $entryPath $projectRoot -Common $common -LockedGuiRoot $lockedGuiRoot
                } catch {
                    Write-Verbose "Cannot resolve the complete native entry: $($_.Exception.Message)"
                    $info=$null
                }
                if (!$info) { $bypass='unresolved-native-inputs' }
            }
            if ($info) {
                $key = $info.Key
                Save-BeBuildIndex -CacheRoot $cacheRoot -Info $info
            }
        }
        $t0.Stop(); $keyMs = [int]$t0.ElapsedMilliseconds
    }
    $lockPath = $null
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
        if ($offlineGui) {
            if (!$overlay) {
                $overlay=New-BeGuiOverlay -Root $projectRoot -Project $boundProject -Entry $entryPath -Gui $offlineGui
                Push-Location -LiteralPath $overlay.Project
                $pushed=$true
            }
            $entryPath=$overlay.Entry
            Assert-BeGuiOverlay $overlay
        }
        if ($RequireOwnership) {
            $diagnostics=[Collections.Generic.List[string]]::new()
            try {
                $checkArgs=@('check',$entryPath,'--ownership')
                if ($ExtraArgs -ccontains '--strip-editor') { $checkArgs+='--strip-editor' }
                Invoke-BeProcess -FilePath $Wang -ArgumentList $checkArgs -TimeoutSeconds $TimeoutSeconds -SlotWaitSeconds $SlotWaitSeconds |
                    ForEach-Object {if ($diagnostics.Count -lt 24){$diagnostics.Add([string]$_)}}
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
        if ($overlay) {Assert-BeGuiOverlay $overlay}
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
        if ($pushed) {Pop-Location}
        if ($overlay) {Close-BeGuiOverlay $overlay}
        if ($stageRoot -and [IO.Directory]::Exists($stageRoot)) {
            try {[IO.Directory]::Delete($stageRoot,$true)} catch {Write-Verbose 'Native compile stage cleanup deferred'}
        }
    }
}

# WBC uses replaceable three-file slots, not the native entries/index layout.
# Only the guard's cache or an isolated run lease may host a sweep.
function Assert-BeWbcCacheRoot([string]$CacheRoot) {
    $guard = Get-BeCacheRoot
    $parent = [IO.Path]::GetDirectoryName($CacheRoot)
    if ($parent -cne $guard) {
        if ([IO.Path]::GetDirectoryName($parent) -cne $guard -or
            [IO.Path]::GetFileName($parent) -cnotmatch '\Arun-[0-9a-f]{32}\z') { throw 'Expected guarded WBC cache' }
        Test-BeCachePath $parent
        if (![IO.File]::Exists((Join-Path $parent '.be-owner'))) { throw 'Expected WBC test lease' }
    }
    if ($CacheRoot -cne [IO.Path]::Combine($parent, 'wbc1')) { throw 'Invalid WBC cache path' }
    if ([IO.Directory]::CreateDirectory($CacheRoot).Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw 'Refusing linked WBC cache'
    }
}

# Keep at most 256 permanent lock files outside the evictable directories.
# A build holds one lock from before slot creation through its last access.
function Enter-BeWbcCacheSlot([string]$CacheRoot, [string]$Key, [switch]$NoWait) {
    if ($Key -cnotmatch '\A[0-9a-f]{64}\z') { throw 'Invalid WBC slot name' }
    Assert-BeWbcCacheRoot $CacheRoot
    $file = [IO.FileInfo]::new([IO.Path]::Combine($CacheRoot, '.be-slot-' + $Key.Substring(0,2) + '.lock'))
    if ($file.LinkTarget) { throw 'Refusing linked WBC lock' }
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        try {
            return [IO.File]::Open($file.FullName, 'OpenOrCreate', 'ReadWrite', 'None')
        } catch [IO.IOException] {
            if ($NoWait) { return $null }
            if ($timer.Elapsed.TotalSeconds -ge 300) { throw "Timed out waiting for WBC cache lock: $Key" }
            Start-Sleep -Milliseconds 100
        }
    }
}

function Invoke-BeWbcCachePrune([string]$CacheRoot, [string]$KeepKey,
        [ValidateRange(1,2147483647)][int]$MaxEntries = 48, [ValidateRange(1,[long]::MaxValue)][long]$MaxBytes = 1GB) {
    Assert-BeWbcCacheRoot $CacheRoot
    $slots = @([IO.DirectoryInfo]::new($CacheRoot).EnumerateDirectories() | Where-Object {
        $_.Name -cmatch '\A[0-9a-f]{64}\z' -and !($_.Attributes -band [IO.FileAttributes]::ReparsePoint)
    })
    # Normal builds stay below both limits without opening any cache files.
    if ($slots.Count -le $MaxEntries -and $slots.Count * (17MB + 4096L) -le $MaxBytes) { return }
    $limits = [ordered]@{'gameplay.wanglib'=16MB; 'gameplay.pack.json'=1MB; 'key.json'=4096}
    $ordered = $slots | Sort-Object @{Expression={ $_.Name -ceq $KeepKey };Descending=$true}, @{Expression='LastWriteTimeUtc';Descending=$true}
    [long]$bytes = 0
    $kept = 0
    foreach ($dir in $ordered) {
        $lock = $null
        try {
            $lock = Enter-BeWbcCacheSlot $CacheRoot $dir.Name -NoWait
            if (!$lock) { continue }
            $stamp = $dir.LastWriteTimeUtc
            $dir.Refresh()
            if (!$dir.Exists -or $dir.LastWriteTimeUtc -ne $stamp -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
            $files = $dir.GetFileSystemInfos()
            if ($files.Length -ne $limits.Count) { continue }
            $size = 0L
            foreach ($file in $files) {
                if ($file -isnot [IO.FileInfo] -or $file.Name -cnotin $limits.Keys -or
                    ($file.Attributes -band [IO.FileAttributes]'ReparsePoint,ReadOnly') -or
                    $file.Length -lt 1 -or $file.Length -gt $limits[$file.Name]) { $size = 0; break }
                $size += $file.Length
            }
            if (!$size) { continue }
            $record = [IO.File]::ReadAllText([IO.Path]::Combine($dir.FullName, 'key.json')) |
                ConvertFrom-Json -AsHashtable -Depth 2 -ErrorAction Stop
            if ($record -isnot [Collections.IDictionary] -or $record.owner -isnot [string] -or
                $record.owner -cne 'be.wbc-cache/1' -or $record.slot -isnot [string] -or
                $record.slot -cne $dir.Name) { continue }
            if ($dir.Name -ceq $KeepKey -or ($kept -lt $MaxEntries -and $bytes + $size -le $MaxBytes)) {
                $bytes += $size
                $kept++
                continue
            }
            foreach ($leaf in $limits.Keys) { [IO.File]::Delete([IO.Path]::Combine($dir.FullName,$leaf)) }
            [IO.Directory]::Delete($dir.FullName, $false)
        } catch {
            Write-Verbose "Deferred WBC cache cleanup for $($dir.Name): $_"
        } finally {
            if ($lock) { $lock.Dispose() }
        }
    }
}
