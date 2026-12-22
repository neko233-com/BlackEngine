#requires -Version 7.5
# An extra check for the editor's production ledger. Existing type checks,
# allowlists, size limits and dependency validation remain authoritative.
function Assert-BePlayerInput([string]$Path) {
    if (!$Path) { return }
    $file = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $leaf = [IO.Path]::GetFileName($file).Split(':')[0].TrimEnd(' ','.')
    if ($leaf -match '\Aproduction\.tsv(?:\.[^\\/]+\.tmp)?\z') {
        throw 'Editor production metadata cannot be a player input'
    }
    # Leave absent optional inputs to their original caller. Inspect only
    # the first line's marker, including for renamed files and link aliases.
    if (![IO.File]::Exists($file)) { return }
    $inputFile = [IO.File]::OpenRead($file)
    try {
        $head = [byte[]]::new([int][Math]::Min(12L,$inputFile.Length))
        $inputFile.ReadExactly($head,0,$head.Length)
        if ([Text.Encoding]::UTF8.GetString($head) -cmatch '\A\uFEFF?BEPROD1(?:\r?\n|\z)') {
            throw 'Editor production metadata cannot be a player input'
        }
    } finally { $inputFile.Dispose() }
}

# Only inspect a fresh private stage, never scan the project or its Editor
# folder. Make this check before a directory is moved or archived en bloc.
function Assert-BePlayerTree([string]$Root) {
    $pending = [Collections.Generic.Stack[string]]::new()
    $pending.Push($Root)
    while ($pending.Count) {
        foreach ($item in Get-ChildItem -LiteralPath $pending.Pop() -Force -ErrorAction Stop) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked player stage entry' }
            if ($item.PSIsContainer) { $pending.Push($item.FullName) }
            else { Assert-BePlayerInput $item.FullName }
        }
    }
}

# Only the three verified, locally built files cross into a project player.
# This accepts no URL, update feed, executable hook or project-provided list.
# Container I/O only. ModulePack verifies these exact bytes in an isolated
# directory. Never expand an archive or resolve a path supplied by an entry.
function Copy-BeMobileModuleSet([string]$Package,[string]$Directory) {
    $ext=[IO.Path]::GetExtension($Package).ToLowerInvariant()
    switch ($ext) {
        '.apk' { $prefix='assets/modules/'; $record='assets/player.identity.json'; $target='android' }
        '.aab' { $prefix='base/assets/modules/'; $record='base/assets/player.identity.json'; $target='android' }
        '.zip' { $prefix='Player/'; $record='player-identity.json'; $target='ios' }
        default { throw 'Expected APK, AAB or iOS project ZIP' }
    }
    $archive=[IO.Compression.ZipFile]::OpenRead($Package)
    try {
        if ($archive.Entries.Count -gt 65536) { throw 'Too many player archive entries' }
        $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($e in $archive.Entries) {
            if (!$seen.Add($e.FullName) -or $e.FullName.Contains('\') -or $e.FullName -cmatch '(?:^|/)\.\.?(?:/|$)') { throw 'Duplicate or ambiguous player archive entry' }
        }
        $limits=[ordered]@{'modules.json'=4MB;'gameplay.pack.json'=1MB;'gameplay.wanglib'=16MB}
        foreach ($leaf in @($limits.Keys)+@('identity')) {
            $isRecord=$leaf -ceq 'identity'
            $name=if ($isRecord) { $record } else { $prefix+$leaf }
            $max=if ($isRecord) { 16KB } else { $limits[$leaf] }
            $item=$archive.GetEntry($name)
            if (!$item -or $item.Length -lt 1 -or $item.Length -gt $max -or (($item.ExternalAttributes -shr 16) -band 0xf000) -eq 0xa000) {
                throw "Missing, linked or oversized archive entry: $name"
            }
            $bytes=[byte[]]::new($item.Length)
            $stream=$item.Open()
            try {
                $stream.ReadExactly($bytes,0,$bytes.Length)
                if ($stream.ReadByte() -ne -1) { throw "Invalid archive entry length: $name" }
            } finally { $stream.Dispose() }
            if ($isRecord) {
                $text=[Text.UTF8Encoding]::new($false,$true).GetString($bytes)
                $identity=& "$PSScriptRoot/player-identity.ps1" -Identity ($text|ConvertFrom-Json -AsHashtable -DateKind String)
            } else {
                $out=[IO.File]::Open((Join-Path $Directory $leaf),'CreateNew','Write','None')
                try { $out.Write($bytes) } finally { $out.Dispose() }
            }
        }
        return [pscustomobject]@{Platform=$target;ApplicationId=$identity.applicationId;Version=$identity.version;Build=$identity.build}
    } finally { $archive.Dispose() }
}
function Assert-BePublishedModules([string]$Path,[object]$Expected) {
    $got=& "$PSScriptRoot/build-wanglib.ps1" -Action Verify -Source $Path | ConvertFrom-Json -DateKind String
    if (!$Expected -or $Expected.inventorySha256 -cnotmatch '^[0-9a-f]{64}$' -or
        $got.inventorySha256 -cne $Expected.inventorySha256 -or $got.sha256 -cne $Expected.sha256) {
        throw 'Published modules differ from the verified gameplay input'
    }
}
function Read-BePlayerModules([string]$Directory,[string]$Platform,[string]$ApplicationId,[string]$Version,
                             [ValidateRange(1,9999)][int]$Build,[switch]$PublishedWeb) {
    # Verify the exact snapshot that will be embedded, even if the caller
    # replaces a file while this helper is reading the three inputs.
    . "$PSScriptRoot/wang.ps1"
    $folder=Get-Item -LiteralPath $Directory -Force
    if (!$folder.PSIsContainer -or $folder.LinkType) { throw 'Expected a private module directory' }
    $files=[ordered]@{}
    $limits=[ordered]@{'gameplay.wanglib'=16MB;'gameplay.pack.json'=1MB;'modules.json'=4MB}
    $scratch=New-BeRunCache
    try {
        foreach ($name in $limits.Keys) {
            $file=Get-Item -LiteralPath (Join-Path $Directory $name) -Force
            if ($file.PSIsContainer -or $file.LinkType -or $file.Length -lt 1 -or $file.Length -gt $limits[$name]) {
                throw "Missing, linked or oversized player module file: $name"
            }
            Assert-BePlayerInput $file.FullName
            $data=[byte[]]::new($file.Length)
            $inputStream=$file.OpenRead()
            try {
                $inputStream.ReadExactly($data,0,$data.Length)
                if ($inputStream.ReadByte() -ne -1) { throw "Module file changed: $name" }
            } finally { $inputStream.Dispose() }
            $files[$name]=$data
            [IO.File]::WriteAllBytes((Join-Path $scratch.FullName $name),$data)
        }
        $manifest=& "$PSScriptRoot/build-wanglib.ps1" -Action Verify -Source $scratch.FullName | ConvertFrom-Json -DateKind String
        if ($manifest.applicationId -cne $ApplicationId -or $manifest.platform -cne $Platform -or
            $manifest.version -cne $Version -or $manifest.build -ne $Build -or $manifest.scope -cne 'gameplay-wbc') {
            throw 'The WBC inventory belongs to a different application, platform, version or build'
        }
        if ($PublishedWeb -or [IO.Path]::Exists("$Directory/index.html") -or [IO.Path]::Exists("$Directory/gameplay.wasm")) {
            if ($Platform -cne 'web' -or ![IO.File]::Exists("$Directory/index.html")) { throw 'Missing Web player index' }
            Assert-BePublishedModules $Directory $manifest
        }
        return [pscustomobject]@{Manifest=$manifest;Files=$files}
    } finally { Close-BeRunCache $scratch }
}
