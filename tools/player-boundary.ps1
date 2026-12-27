#requires -Version 7.5
# Editor and PM directories are private. Underscores only mark the start of
# asset path segments, never an ordinary runtime name such as hud_small.png.
# Match case variants that alias the same folder on Windows and macOS.
function Test-BeEditorPath([string]$Relative) {
    return $Relative -match '(?:\A|[\\/])(?:editor|pm)[. ]*(?:[\\/]|$)' -or
        $Relative -match '(?:\A|[\\/])assets[. ]*[\\/](?:[^\\/]+[\\/])*_'
}

function Assert-BePlayerInput([string]$Path,[string]$Root='') {
    if (!$Path) { return }
    $file = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $leaf = [IO.Path]::GetFileName($file).Split(':')[0].TrimEnd(' ','.')
    if ($leaf -match '\Aproduction\.tsv(?:\.[^\\/]+\.tmp)?\z') {
        throw 'Editor production metadata cannot be a player input'
    }
    $relative=if ($Root) { [IO.Path]::GetRelativePath($Root,$file) } else { $file }
    if (!$Root -and (Test-BeEditorPath $relative)) {
        # An outer checkout or project itself may be named Editor, PM or _Game.
        for ($dir=[IO.Path]::GetDirectoryName($file); $dir; $dir=[IO.Path]::GetDirectoryName($dir)) {
            if ([IO.File]::Exists((Join-Path $dir 'blackengine.project.json'))) {
                $relative=[IO.Path]::GetRelativePath($dir,$file)
                break
            }
        }
    }
    if ((Test-BeEditorPath $relative) -or $leaf -match '\.beui(?:\.[^\\/]+\.tmp)?\z') {
        throw "Editor-only player input: $relative"
    }
    # Leave absent optional inputs to their original caller. Inspect only
    # the first line's marker, including for renamed files and link aliases.
    if (![IO.File]::Exists($file)) { return }
    $inputFile = [IO.File]::OpenRead($file)
    try {
        $head = [byte[]]::new([int][Math]::Min(24L,$inputFile.Length))
        $inputFile.ReadExactly($head,0,$head.Length)
        $prefix=[Text.Encoding]::UTF8.GetString($head)
        if ($prefix -cmatch '\A\uFEFF?BEPROD1(?:\r?\n|\z)') {
            throw 'Editor production metadata cannot be a player input'
        }
        if ($prefix -cmatch '\A\uFEFF?BE(?:UI|SETTINGS|INSPECTOR|PREVIEW|GUIDE|PANELS?|EXT|ACTION|DRAW|FIELDS)1(?:\r?\n|\z)') {
            throw 'Editor-only declaration cannot be a player input'
        }
    } finally { $inputFile.Dispose() }
}

# Stage only runtime Wang sources. Check the original and the copy, keep
# paths relative to the selected source root and never descend into Editor.
function Copy-BePlayerSources([string]$Source,[string]$Destination,[string[]]$ModuleFiles) {
    $base=Get-Item -Force -LiteralPath $Source -ErrorAction Stop
    if (!$base.PSIsContainer -or $base.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw 'Refusing a linked game source'
    }
    if ([IO.Path]::Exists($Destination)) { throw 'Expected a fresh player source directory' }
    $pending=[Collections.Generic.Stack[IO.DirectoryInfo]]::new()
    $pending.Push($base)
    [void][IO.Directory]::CreateDirectory($Destination)
    while ($pending.Count) {
        $dir=$pending.Pop()
        foreach ($file in $dir.EnumerateFileSystemInfos()) {
            if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw "Refusing a linked game source: $file"}
            if ($file -is [IO.DirectoryInfo]) {
                if (!(Test-BeEditorPath $file.Name)) { $pending.Push($file) }
                continue
            }
            if ($file.Extension -cne '.wang') {continue}
            $path=[IO.Path]::GetRelativePath($base.FullName,$file.FullName)
            if ($ModuleFiles -and ('src/'+$path.Replace('\','/')) -cnotin $ModuleFiles) {continue}
            if ((Get-Item -Force -LiteralPath $file.FullName).LinkType) {throw "Refusing a linked game source: $file"}
            $out=Join-Path $Destination $path
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($out))
            [IO.File]::Copy($file.FullName,$out)
            Assert-BePlayerInput $out $Destination
        }
    }
}

# This graph is the compiler's resolved dependency closure, including
# transitive modules. Check before consulting any cached player image.
function Assert-BePlayerGraph($Report) {
    if ($Report.format -cne 'wang-package-graph/portable-1' -or !$Report.ok) {throw 'Expected a portable Player module graph'}
    foreach ($row in $Report.graph.modules) {
        $identity=$row.identity
        if ($identity.kind -ceq 'embedded') {continue}
        if ((Test-BeEditorPath $identity.root) -or (Test-BeEditorPath $identity.file)) {
            throw "Editor-only module in player dependency graph: $($identity.file)"
        }
    }
}

# Only inspect a fresh private stage, never scan the project or its Editor
# folder. Make this check before a directory is moved or archived en bloc.
function Assert-BePlayerTree([string]$Root,[switch]$NoSources) {
    $pending = [Collections.Generic.Stack[string]]::new()
    $pending.Push($Root)
    $editorFolder=$false
    while ($pending.Count) {
        foreach ($item in Get-ChildItem -LiteralPath $pending.Pop() -Force -ErrorAction Stop) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked player stage entry' }
            if ($item.PSIsContainer) {
                if (Test-BeEditorPath ([IO.Path]::GetRelativePath($Root,$item.FullName))) {$editorFolder=$true}
                $pending.Push($item.FullName)
            } else {
                Assert-BePlayerInput $item.FullName $Root
                if ($NoSources -and $item.Extension -ieq '.wang') {throw "Wang source in player output: $($item.Name)"}
            }
        }
    }
    if ($editorFolder) {throw 'Editor-only directory in player output'}
}

# The iOS HD folder is renamed inside the player. Check project-relative
# names first and copy only the layers actually requested by the manifest.
function Copy-BePlayerHdLayers([string]$Project,[string]$Destination) {
    $base=Join-Path $Project 'assets/hd/mini'
    $manifest=Join-Path $base 'manifest.json'
    if (![IO.File]::Exists($manifest)) {return}
    foreach ($path in "$Project/assets","$Project/assets/hd",$base,$manifest) {
        $item=Get-Item -LiteralPath $path -Force
        if ($item.LinkType -or $item.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Linked HD asset'}
    }
    Assert-BePlayerInput $manifest $Project
    if ($item.Length -gt 4096) {throw 'Oversized HD manifest'}
    $bytes=[IO.File]::ReadAllBytes($manifest)
    $meta=[Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]0xfeff) | ConvertFrom-Json -AsHashtable
    if ($meta.files -isnot [array] -or $meta.files.Count -notin 1..64 -or $meta.files.Count -ne $meta.layers) {
        throw 'Invalid HD layer list'
    }
    [void][IO.Directory]::CreateDirectory($Destination)
    foreach ($name in $meta.files) {
        if ($name -isnot [string] -or $name -notmatch '\A[^/\\:]+\.(?:png|jpe?g)\z') {throw 'Invalid HD layer name'}
        $path=Join-Path $base $name
        Assert-BePlayerInput $path $Project
        $layer=Get-Item -LiteralPath $path -Force
        if ($layer.PSIsContainer -or $layer.LinkType -or $layer.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw 'Expected an unlinked HD layer'
        }
        [IO.File]::Copy($path,(Join-Path $Destination $name))
    }
    [IO.File]::WriteAllBytes((Join-Path $Destination 'manifest.json'),$bytes)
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
            if ((Test-BeEditorPath $e.FullName) -or $e.FullName -match '\.(?:wang|beui)$') {throw 'Editor-only data or Wang source in player archive'}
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
        foreach ($file in $manifest.compiled) {
            if (Test-BeEditorPath $file) {throw "Editor-only module in player inventory: $file"}
        }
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

# Bundle only the exact bytes that passed the shared runtime asset validation.
function Copy-BeDesktopMedia([string]$Directory,[string]$TexturePath,[string]$AudioPath) {
    foreach ($path in @($TexturePath,$AudioPath)) {
        if (!$path) { continue }
        Assert-BePlayerInput $path
        $payload=[IO.File]::ReadAllBytes((Get-Item -LiteralPath $path).FullName)
        if ($path -ceq $TexturePath) {
            & "$PSScriptRoot/update-player.ps1" -Texture -ValidatePayload $payload
            $leaf='default.betex'
        } else {
            & "$PSScriptRoot/update-player.ps1" -Audio -ValidatePayload $payload
            $leaf='default.beaudio'
        }
        [IO.File]::WriteAllBytes((Join-Path $Directory $leaf),$payload)
    }
}
