#requires -Version 7.7
# This file runs before the compiler exists. Load resolve-gui.ps1 first.
function Get-BeBootstrapTarget {
    $os=if ($IsWindows) { 'windows' } elseif ($IsMacOS) { 'macos' } elseif ($IsLinux) { 'linux' } else { throw 'Unsupported desktop OS' }
    $arch=[Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLowerInvariant()
    if ($arch -notin 'x64','arm64') { throw "Unsupported architecture $arch" }
    "$os-$arch"
}

function Get-BeRuntimeBundle([string]$Bundle) {
    if (!$Bundle) { $Bundle="$PSScriptRoot/../../bootstrap/$(Get-BeBootstrapTarget)" }
    [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Bundle))
}

function Assert-BeRuntimePath([string]$Path) {
    $node=[IO.Path]::GetFullPath($Path)
    while ($node) {
        if ([IO.Path]::Exists($node) -and ([IO.File]::GetAttributes($node) -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Linked bootstrap path refused: $node"
        }
        $node=[IO.Path]::GetDirectoryName($node)
    }
}

function Get-BeRuntimeHash([string]$File) {
    [IO.Stream]$inputStream=[IO.File]::OpenRead($File)
    try { [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($inputStream)) }
    finally { $inputStream.Dispose() }
}

function Get-BeRuntimeAsset([string]$Kind,[string]$Target,$Pin) {
    if ($Kind -ceq 'gui') { return "wang-gui-$($Pin.Tag)-$Target.zip" }
    $suffix=if ($IsWindows) { '.exe' } else { '' }
    "blackengine-wang-$Target$suffix"
}

function Test-BeGuiRuntimeFile([string]$Name) {
    # Keep the private-font licences and selector. No scripts, hooks or tests.
    $Name -cmatch '\A(?:wang\.toml|src/(?:[A-Za-z0-9_-]+/)*[A-Za-z0-9_-]+\.wang|fonts/(?:private/)?(?:Noto(?:Sans|Serif)SC-Regular\.ttf|OFL-Noto(?:Sans|Serif)SC\.txt|README\.md|manifest\.json))\z'
}

function Get-BeGuiRuntimeFiles([string]$Path,[switch]$Source,[switch]$SourcesOnly) {
    Assert-BeRuntimePath $Path
    $files=[Collections.Generic.List[string]]::new()
    $dirs=[Collections.Generic.Stack[string]]::new()
    $dirs.Push($Path)
    $length=0L
    while ($dirs.Count) {
        $directory=$dirs.Pop()
        foreach ($item in [IO.Directory]::EnumerateFileSystemEntries($directory)) {
            $name=[IO.Path]::GetRelativePath($Path,$item).Replace('\','/')
            if ($Source -and $name -cnotmatch '^(src|fonts)(/|$)|^wang\.toml$') { continue }
            if ($SourcesOnly -and $name -ceq 'fonts' -and $Source) {continue}
            if ($SourcesOnly -and $name -ceq 'fonts') {throw 'Unexpected fonts in source-only GUI tree'}
            $attributes=[IO.File]::GetAttributes($item)
            if ($attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked GUI tree member: $name" }
            if ($attributes -band [IO.FileAttributes]::Directory) {
                if ($name -cnotmatch '\A(?:src(?:/[A-Za-z0-9_-]+)*|fonts(?:/private)?)\z') { throw "Unexpected GUI tree directory: $name" }
                $dirs.Push($item)
                continue
            }
            if (!(Test-BeGuiRuntimeFile $name)) {
                if ($Source -and $name -clike 'fonts/*') { continue }
                throw "Unexpected GUI tree member: $name"
            }
            $length+=([IO.FileInfo]$item).Length
            if ($length -gt 128MB -or $files.Count -ge 512) { throw 'GUI tree exceeds budget' }
            $files.Add($name)
        }
    }
    $requiredFiles=@('wang.toml','src/gui.wang')
    if (!$SourcesOnly) {$requiredFiles+=@('fonts/private/manifest.json','fonts/private/NotoSansSC-Regular.ttf','fonts/private/NotoSerifSC-Regular.ttf')}
    foreach ($required in $requiredFiles) {
        if (!$files.Contains($required)) { throw "Incomplete GUI tree: $required" }
    }
    $files.Sort([StringComparer]::Ordinal)
    $files
}

function Get-BeGuiTreeHash([string]$Path,[switch]$Source,[switch]$SourcesOnly) {
    $lines=[Text.StringBuilder]::new()
    foreach ($name in Get-BeGuiRuntimeFiles $Path -Source:$Source -SourcesOnly:$SourcesOnly) {
        $null=$lines.Append($name).Append(' ').Append((Get-BeRuntimeHash "$Path/$name")).Append([char]10)
    }
    [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($lines.ToString())))
}

function Read-BeRuntimeLock([string]$Bundle,[string]$Editor) {
    $manifest=Join-Path $Bundle 'runtime.json'
    Assert-BeRuntimePath $manifest
    if (![IO.File]::Exists($manifest)) { throw "Missing trusted bootstrap manifest: $manifest. Restore it from the installer." }
    if (([IO.FileInfo]$manifest).Length -gt 8192) { throw 'Oversized bootstrap manifest' }
    $bytes=[IO.File]::ReadAllBytes($manifest)
    $text=[Text.UTF8Encoding]::new($false,$true).GetString($bytes)
    $options=[Text.Json.JsonDocumentOptions]::new()
    $options.AllowDuplicateProperties=$false
    $options.MaxDepth=4
    $document=[Text.Json.JsonDocument]::Parse($text,$options)
    try {
        if ($document.RootElement.ValueKind -ne [Text.Json.JsonValueKind]::Object) { throw 'Invalid runtime manifest object' }
        $lock=$text | ConvertFrom-Json -AsHashtable -DateKind String
    } finally { $document.Dispose() }
    foreach ($field in 'schema','target','release') {
        if ($lock[$field] -isnot [string]) { throw "Invalid bootstrap $field" }
    }
    if ($lock.schema -cne 'be.desktop/1' -or $lock.target -cne (Get-BeBootstrapTarget)) { throw 'Wrong bootstrap schema or target' }
    if ($lock.release -cnotmatch '\A[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?\z') { throw 'Invalid release version' }
    $pin=Read-BeGuiPin ([IO.File]::ReadAllText("$Editor/wang.toml")) ([IO.File]::ReadAllText("$Editor/wang.lock"))
    foreach ($field in 'git','tag','commit','tree') {
        if ($lock.gui -isnot [Collections.IDictionary] -or $lock.gui[$field] -isnot [string]) { throw 'Invalid GUI pin' }
    }
    if ($lock.gui.git -cne $pin.Git -or $lock.gui.tag -cne $pin.Tag -or $lock.gui.commit -cne $pin.Commit -or
        $lock.gui.tree -cnotmatch '\A[a-f0-9]{64}\z') { throw 'Bootstrap GUI pin differs from editor/wang.lock' }
    foreach ($kind in 'wang','gui') {
        $asset=$lock[$kind]
        $limit=if ($kind -eq 'wang') { 512MB } else { 128MB }
        if ($asset -isnot [Collections.IDictionary] -or $asset.file -isnot [string] -or $asset.sha256 -isnot [string] -or
            $asset.file -cne (Get-BeRuntimeAsset $kind $lock.target $pin) -or $asset.sha256 -cnotmatch '\A[a-f0-9]{64}\z' -or
            $asset.bytes -isnot [long] -or $asset.bytes -lt 1 -or $asset.bytes -gt $limit) { throw "Invalid bootstrap asset: $kind" }
    }
    if ($lock.wang.Contains('delivery')) {
        $record=Get-Content -LiteralPath "$Editor/wang-release.json" -Raw | ConvertFrom-Json -AsHashtable
        if ($lock.wang.delivery -cne 'release' -or $record.schema -cne 'be.editor-wang-release/1' -or
            $lock.wang.version -cne $record.version -or $lock.wang.sha256 -cne $record.assets[$lock.target].compilerSha256) {
            throw 'Compiler delivery does not match the pinned Wang release'
        }
    }
    $lock.digest=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes))
    $lock
}

function Get-BeBundledGuiRoot {
    param([string]$Editor,[string]$WangHome,[string]$Bundle)
    if (!$WangHome) { return $null }
    $store=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($WangHome))
    $generation=[IO.Path]::GetFileName([IO.Path]::GetDirectoryName($store))
    if ([IO.Path]::GetFileName($store) -cne 'wang-home' -or $generation -cnotmatch '\Abe-runtime-([a-f0-9]{64})-[a-f0-9]{32}\z') { return $null }
    $digest=$Matches[1]
    $lock=Read-BeRuntimeLock (Get-BeRuntimeBundle $Bundle) $Editor
    if ($digest -cne $lock.digest) { throw 'Installed runtime differs from trusted bootstrap manifest' }
    # A path dependency. Never masquerade as an installed Git selector.
    $gui=Join-Path ([IO.Path]::GetDirectoryName($store)) 'wang-gui'
    if ((Get-BeGuiTreeHash $gui -SourcesOnly:($lock.wang.Contains('delivery'))) -cne $lock.gui.tree) { throw 'Installed GUI tree hash mismatch' }
    $gui
}

function Save-BeRuntimeAsset([Uri]$Base,$Asset,[string]$Out,[bool]$Official) {
    $handler=[Net.Http.HttpClientHandler]::new()
    $handler.AllowAutoRedirect=$false
    $handler.UseCookies=$false
    $client=[Net.Http.HttpClient]::new($handler)
    $deadline=[Threading.CancellationTokenSource]::new([TimeSpan]::FromMinutes(3))
    try {
        $client.DefaultRequestHeaders.UserAgent.ParseAdd('BlackEngine-Bootstrap/1')
        $url=[Uri]::new($Base,$Asset.file)
        for ($hop=0; $hop -le 3; ++$hop) {
            $response=$client.GetAsync($url,[Net.Http.HttpCompletionOption]::ResponseHeadersRead,$deadline.Token).GetAwaiter().GetResult()
            try {
                if ([int]$response.StatusCode -in 301,302,303,307,308) {
                    $next=[Uri]::new($url,$response.Headers.Location)
                    if (!$Official -or $next.Scheme -ne 'https' -or !$next.IsDefaultPort -or $next.UserInfo -or
                        $next.Host -notin 'github.com','release-assets.githubusercontent.com','objects.githubusercontent.com') {
                        throw 'Refused bootstrap redirect'
                    }
                    $url=$next
                    continue
                }
                if ([int]$response.StatusCode -ne 200) { throw "Download returned HTTP $([int]$response.StatusCode)" }
                $size=$response.Content.Headers.ContentLength
                if ($null -ne $size -and $Asset.bytes -gt 0 -and $size -ne $Asset.bytes) { throw 'Download length mismatch' }
                $from=$response.Content.ReadAsStream($deadline.Token)
                $to=[IO.File]::Open($Out,'CreateNew','Write','None')
                try {
                    $limit=if ($Asset.bytes -gt 0) {$Asset.bytes} else {256MB}
                    $buffer=[byte[]]::new(65536)
                    while (($count=$from.ReadAsync($buffer,0,$buffer.Length,$deadline.Token).GetAwaiter().GetResult()) -gt 0) {
                        if ($to.Position+$count -gt $limit) { throw 'Download exceeds pinned length' }
                        $to.Write($buffer,0,$count)
                    }
                } finally { $to.Dispose() }
                return
            } finally { $response.Dispose() }
        }
        throw 'Too many bootstrap redirects'
    } finally { $deadline.Dispose(); $client.Dispose() }
}

function Assert-BeRuntimeAsset([string]$File,$Asset) {
    Assert-BeRuntimePath $File
    if (![IO.File]::Exists($File) -or ([IO.FileInfo]$File).Length -ne $Asset.bytes) { throw "Missing or wrong length: $($Asset.file)" }
    if ((Get-BeRuntimeHash $File) -cne $Asset.sha256) { throw "Bootstrap hash mismatch: $($Asset.file)" }
}

function Copy-BeRuntimeAsset($Asset,[string]$Out,[string]$Bundle,$SelectedMirror,[bool]$Offline,[string]$Release,[switch]$AsyncDisk) {
    $source='bundled'
    $file=Join-Path $Bundle $Asset.file
    Assert-BeRuntimePath $file
    $usable=[IO.File]::Exists($file)
    if ($usable -and $selectedMirror) {
        # An explicit mirror can repair a damaged payload without changing the installer.
        $usable=([IO.FileInfo]$file).Length -eq $Asset.bytes -and (Get-BeRuntimeHash $file) -ceq $Asset.sha256
    }
    if (!$usable) {
        $source=if ($selectedMirror) { 'mirror' } else { 'github' }
        if ($selectedMirror -is [string]) {
            $file=Join-Path $selectedMirror $Asset.file
        } else {
            if ($Offline) { throw "Asset unavailable offline: $($Asset.file). Supply a local -Mirror or restore the installation." }
            $base=if ($selectedMirror) { $selectedMirror } else { [Uri]"https://github.com/neko233-com/BlackEngine/releases/download/v$Release/" }
            try { Save-BeRuntimeAsset $base $Asset $Out ($source -eq 'github') }
            catch { throw "Cannot acquire $($Asset.file) from $source. Retry with -Mirror. $($_.Exception.Message)" }
            $file=$null
        }
    }
    if ($file) {
        Assert-BeRuntimePath $file
        if (![IO.File]::Exists($file) -or ([IO.FileInfo]$file).Length -ne $Asset.bytes) { throw "Unavailable or wrong length: $($Asset.file)" }
        if ($AsyncDisk) {
            $from=$to=$null
            try {
                $from=[IO.FileStream]::new($file,'Open','Read','Read',65536,$true)
                $to=[IO.FileStream]::new($Out,'CreateNew','Write','None',65536,$true)
                return @{source=$source;from=$from;to=$to;task=$from.CopyToAsync($to)}
            } catch {
                if ($from) { $from.Dispose() }
                if ($to) { $to.Dispose() }
                throw
            }
        }
        [IO.File]::Copy($file,$Out)
    }
    Assert-BeRuntimeAsset $Out $Asset
    $source
}

# Execute only trusted host functions. Each request writes to its own private
# staging path. No extraction, pointer publication or package execution here.
function Invoke-BeRuntimeTransfer($Request,[switch]$AsyncDisk) {
    $ErrorActionPreference='Stop'
    try {
        $source=Copy-BeRuntimeAsset $Request.asset $Request.out $Request.bundle $Request.mirror $Request.offline $Request.release -AsyncDisk:$AsyncDisk
        [pscustomobject]@{index=$Request.index;file=$Request.asset.file;source=$source;error=''}
    } catch {
        [pscustomobject]@{index=$Request.index;file=$Request.asset.file;source='';error=$_.Exception.Message}
    }
}

function Copy-BeRuntimeBatch {
    param($Lock,[string]$Bundle,$Mirror,[switch]$Offline,[ValidateRange(1,4)][int]$Jobs=2,[string]$Zip,[string]$Exe)
    $queue=@(
        @{index=0;asset=$Lock.gui;out=$Zip;bundle=$Bundle;mirror=$Mirror;offline=$Offline.IsPresent;release=$Lock.release}
        @{index=1;asset=$Lock.wang;out=$Exe;bundle=$Bundle;mirror=$Mirror;offline=$Offline.IsPresent;release=$Lock.release}
    )
    $bundled=!$Mirror -and [IO.File]::Exists("$Bundle/$($Lock.gui.file)") -and [IO.File]::Exists("$Bundle/$($Lock.wang.file)")
    if ($Jobs -eq 1 -or $bundled) {
        # Keep the fast filesystem clone path for an intact local install.
        $rows=@(foreach ($item in $queue) {Invoke-BeRuntimeTransfer $item})
    } elseif ($Offline -or $Mirror -is [string]) {
        # The two pinned files can be read together without spawning PowerShell
        # workers on the offline path. Drain every transfer even on failure.
        $rows=@(foreach ($item in $queue) {Invoke-BeRuntimeTransfer $item -AsyncDisk})
        foreach ($row in $rows) {
            if ($row.error) { continue }
            $copy=$row.source
            $row.source=$copy.source
            try {
                try { $null=$copy.task.GetAwaiter().GetResult() }
                finally { $copy.from.Dispose();$copy.to.Dispose() }
                $item=$queue[$row.index]
                Assert-BeRuntimeAsset $item.out $item.asset
            } catch { $row.error=$_.Exception.Message }
        }
    } else {
        $runtimeFile=$PSCommandPath
        $rows=@($queue | ForEach-Object -ThrottleLimit $Jobs -Parallel {
            $ErrorActionPreference='Stop'
            $item=$_
            . $using:runtimeFile
            Invoke-BeRuntimeTransfer $item
        })
    }
    if ($rows.Count -ne $queue.Count) {throw 'Incomplete bootstrap transfer results'}
    $issues=[Collections.Generic.List[string]]::new()
    $ordered=foreach ($item in $queue) {
        $row=@($rows.Where({$_.index -eq $item.index}))
        if ($row.Count -ne 1 -or $row[0].file -cne $item.asset.file) {throw 'Invalid bootstrap transfer result'}
        if ($row[0].error) { $issues.Add("$($item.asset.file): $($row[0].error)") }
        [ordered]@{file=$item.asset.file;source=$row[0].source}
    }
    if ($issues.Count) {throw ($issues -join ' | ')}
    $ordered
}

# Windows SDK receipts bind the exact compiler digest. New distributions
# carry the pinned release record, legacy installations carry the executable.
function Get-BeWindowsCompilerDigest([string]$Install,$Files) {
    $name='editor/wang-release.json'
    $property=[Text.Json.JsonElement]::new()
    if (!$Files.TryGetProperty($name,[ref]$property)) {
        $name='bootstrap/windows-x64/blackengine-wang-windows-x64.exe'
        $property=$Files.GetProperty($name)
    }
    $path=Join-Path $Install $name
    Assert-BeRuntimePath $path
    $digest=Get-BeRuntimeHash $path
    if ($property.GetString() -cne $digest) {throw 'Windows compiler source differs from the installation'}
    if ($name.EndsWith('.exe')) {return $digest}
    $record=Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable
    $expected=$record.assets['windows-x64'].compilerSha256
    if ($record.schema -cne 'be.editor-wang-release/1' -or $expected -cnotmatch '\A[a-f0-9]{64}\z') {throw 'Invalid Windows compiler pin'}
    return $expected
}
