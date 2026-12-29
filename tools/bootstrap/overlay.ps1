#requires -Version 7.7
# Load guard.ps1 and resolve-gui.ps1 first. This is the cold source-binding
# step only; Wang still checks the entry, resolves symbols and builds it.
. "$PSScriptRoot/runtime.ps1"

function Get-BeOverlayRelative([string]$Base,[string]$File) {
    $rel=[IO.Path]::GetRelativePath($Base,$File).Replace('\','/')
    if ($rel -cmatch '^(?:\.\.|/)|(?:^|/)(?:build|dist|\.[^/]*)(?:/|$)|[:\x00-\x1f]' -or [IO.Path]::IsPathRooted($rel)) {
        throw "Outside GUI source boundary: $rel"
    }
    return $rel
}

function Add-BeOverlayFile($State,[string]$File,[switch]$Gui) {
    if ($State.Files.ContainsKey($File)) { return $State.Files[$File] }
    $rel=if ($Gui) { Get-BeOverlayRelative $State.SourceGui $File } else { Get-BeOverlayRelative $State.Base $File }
    if ($rel -cnotmatch '(?:^|/)(?:wang\.(?:toml|lock)|[\w.-]+\.wang)\z') { throw "Unsupported GUI overlay file: $rel" }
    Assert-BeRuntimePath $File
    $item=Get-Item -LiteralPath $File -Force
    if ($item.PSIsContainer -or $item.LinkType -or $item.Length -gt 2MB -or
        (!$IsWindows -and ($item.UnixStat.ItemType -ne 'File' -or $item.UnixStat.HardlinkCount -ne 1))) {
        throw "Invalid GUI overlay source: $rel"
    }
    if ($State.Files.Count -ge 1024 -or $State.Bytes+$item.Length -gt 32MB) { throw 'GUI overlay exceeds source budget' }
    $State.Bytes+=$item.Length
    $dest=if ($Gui) { Join-Path $State.Gui $rel } else { Join-Path $State.Mirror $rel }
    if ([IO.Path]::Exists($dest)) { throw "Overlapping GUI overlay input: $rel" }
    $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
    $bytes=[IO.File]::ReadAllBytes($File)
    $hash=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes))
    $shadow=$hash
    if (!$Gui -and $item.Name -ceq 'wang.toml') {
        $body=$State.Utf8.GetString($bytes)
        # Match Full's local Spine2D binding in the private source mirror.
        # Resolve the SDK only if this entry actually imports it.
        if ($rel -cin 'editor/wang.toml','wang.toml') {
            $sdk=if ($rel -ceq 'editor/wang.toml') {'../packages/BlackEngine-Spine2D'} else {'packages/BlackEngine-Spine2D'}
            $body=$body.Replace('spine2d = { git = "https://github.com/neko233-com/BlackEngine-Spine2D", branch = "main" }',('spine2d = { path = "'+$sdk+'" }'))
        }
        if ($File -ceq $State.Manifest -or $body -cmatch '(?m)\bgit\s*=') {
            # A relative import can cross another GUI package (e.g. the
            # skinned mesh module). Only the exact same locked identity may
            # share this binding. No second selector or Git origin is allowed.
            $lock=Add-BeOverlayFile $State (Join-Path $item.DirectoryName 'wang.lock')
            $pin=Read-BeGuiPin $body ([IO.File]::ReadAllText($lock.Path,$State.Utf8))
            if ($pin.Git -cne $State.Pin.Git -or $pin.Commit -cne $State.Pin.Commit -or $pin.Tag -cne $State.Pin.Tag) {
                throw 'Conflicting GUI pin in offline closure'
            }
            $path=[IO.Path]::GetRelativePath([IO.Path]::GetDirectoryName($dest),$State.Gui).Replace('\','/')
            if ($path -cnotmatch '\A(?:\.\./)+(?:[\w-]+/)*gui\z') { throw 'Invalid GUI overlay binding path' }
            $body=ConvertTo-BeGuiPath -Manifest $body -Path '../gui'
            $body=$body.Replace('gui = { path = "../gui" }',('gui = { path = "'+$path+'" }'))
            if ($body -cmatch '(?m)\bgit\s*=') { throw "Unexpected Git binding in offline GUI closure: $File" }
        }
        $bytes=$State.Utf8.GetBytes($body)
        $shadow=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes))
    }
    [IO.File]::WriteAllBytes($dest,$bytes)
    $record=[pscustomobject]@{File=$File;Path=$dest;Original=$hash;Shadow=$shadow}
    $State.Files.Add($File,$record)
    $record
}

function Read-BeOverlayManifest($State,[string]$Folder,[switch]$Gui) {
    if ($State.Packages.ContainsKey($Folder)) { return $State.Packages[$Folder] }
    $meta=Add-BeOverlayFile $State (Join-Path $Folder 'wang.toml') -Gui:$Gui
    $lock=Join-Path $Folder 'wang.lock'
    if ([IO.File]::Exists($lock)) { $null=Add-BeOverlayFile $State $lock -Gui:$Gui }
    $body=[IO.File]::ReadAllText($meta.Path,$State.Utf8)
    if ($body -cmatch '(?m)\b(?:git|registry|workspace|vendor)\s*=|^\s*\[(?:workspace|dependencies\.)' -or
        $body -cnotmatch '(?m)^\s*entry\s*=\s*"((?:\.\./)*(?:[\w-]+/)*[\w.-]+\.wang)"\s*$') {
        throw "Unsupported offline GUI manifest: $Folder"
    }
    $entry=[IO.Path]::GetFullPath($Matches[1],$Folder)
    $deps=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    foreach ($match in [regex]::Matches($body,'(?m)^\s*(\w+)\s*=\s*\{\s*path\s*=\s*"((?:\.\./)*(?:[\w-]+/)*[\w-]+)"\s*\}\s*$')) {
        $name=$match.Groups[1].Value
        $target=[IO.Path]::GetFullPath($match.Groups[2].Value,$Folder)
        if ($meta.Original -cne $meta.Shadow -and $name -ceq 'gui') { $target=$State.SourceGui }
        else { $null=Get-BeOverlayRelative $State.Base $target }
        $deps.Add($name,$target)
    }
    $pkg=[pscustomobject]@{Folder=$Folder;Entry=$entry;Deps=$deps;Gui=[bool]$Gui}
    $State.Packages.Add($Folder,$pkg)
    return $pkg
}

function Copy-BeOverlayAncestors($State,[string]$File) {
    # A nearer manifest can change resolution. Remember both its presence
    # and its absence, including for cross-package relative imports.
    $dir=[IO.Path]::GetDirectoryName($File)
    while ($dir -and $State.Dirs.Add($dir)) {
        foreach ($leaf in 'wang.toml','wang.lock') {
            $meta=Join-Path $dir $leaf
            if ([IO.Path]::Exists($meta)) {
                $null=Add-BeOverlayFile $State $meta
            } elseif ([IO.FileInfo]::new($meta).LinkTarget) {
                throw "Linked GUI overlay metadata: $meta"
            } else { $State.Absent.Add($meta) }
        }
        if ($dir -ceq $State.Base) { break }
        $dir=[IO.Path]::GetDirectoryName($dir)
    }
}

function Copy-BeOverlayClosure($State,[string]$Entry,[string]$Project) {
    $queue=[Collections.Generic.Queue[object]]::new()
    $app=Read-BeOverlayManifest $State $Project
    if (!$app.Deps.ContainsKey('gui')) { throw 'Missing GUI path binding' }
    $queue.Enqueue(@($Entry,$app))
    while ($queue.Count) {
        $file,$pkg=$queue.Dequeue()
        if ($State.Files.ContainsKey($file)) { continue }
        $copy=Add-BeOverlayFile $State $file -Gui:$pkg.Gui
        if (!$pkg.Gui) { Copy-BeOverlayAncestors $State $file }
        $body=[IO.File]::ReadAllText($copy.Path,$State.Utf8)
        if ($body -match '(?i)\b(?:include_?(?:bytes|str|text|file)|embed_?(?:bytes|file))\s*!?\s*\(') {
            throw "Unsupported byte inclusion in GUI overlay: $file"
        }
        if ($body -cmatch '(?m)^(?![ \t]*(?://|import\b))[^\r\n]*\bimport\s+(?:r#*|)"') {
            throw "Unsupported inline GUI overlay import: $file"
        }
        # This intentionally accepts only existing one-line Wang imports.
        # No arbitrary file name, executable or package hook is interpreted.
        foreach ($line in [regex]::Matches($body,'(?m)^[ \t]*(?:pub[ \t]+)?import\b[^\r\n]*')) {
            if ($line.Value -cnotmatch '^\s*import\s+(?:"((?:\.\./)*(?:[\w-]+/)*[\w.-]+\.wang)"|(\w+))(?:\s+as\s+\w+)?\s*;\s*(?://.*)?$') {
                throw "Unsupported GUI overlay import: $file"
            }
            $local=$Matches[1];$alias=$Matches[2]
            if ($local) {
                $next=[IO.Path]::GetFullPath($local,[IO.Path]::GetDirectoryName($file))
                $queue.Enqueue(@($next,$pkg))
            } elseif ($pkg.Deps.ContainsKey($alias)) {
                $path=$pkg.Deps[$alias]
                $dep=Read-BeOverlayManifest $State $path -Gui:($path -ceq $State.SourceGui)
                $queue.Enqueue(@($dep.Entry,$dep))
            }
            # Wang resolves built-in packages, and rejects any unknown name.
        }
    }
    if (!$State.Files.ContainsKey((Join-Path $State.SourceGui 'src/gui.wang'))) { throw 'Entry does not use the verified GUI' }
    $State.Count=$State.Files.Count
}

function New-BeGuiOverlay {
    param([Parameter(Mandatory)][string]$Root,[Parameter(Mandatory)][string]$Project,
          [Parameter(Mandatory)][string]$Entry,[Parameter(Mandatory)][string]$Gui,
          [string]$Bundle=$env:BLACKENGINE_BUNDLE)
    $root=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Root))
    $project=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Project))
    $entry=[IO.Path]::GetFullPath($Entry,$project)
    $engine=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
    $editor=Join-Path $engine 'editor'
    if ($root -cne $engine -and ($root -cne $editor -or $project -cne $editor)) { throw 'Invalid GUI overlay root' }
    $projRel=Get-BeOverlayRelative $engine $project
    $entryRel=Get-BeOverlayRelative $project $entry
    if (!$entryRel.EndsWith('.wang',[StringComparison]::Ordinal)) { throw 'Expected a Wang overlay entry' }
    Assert-BeRuntimePath (Join-Path $project 'wang.toml')
    Assert-BeRuntimePath (Join-Path $project 'wang.lock')
    Assert-BeRuntimePath $entry
    $verified=Get-BeBundledGuiRoot -Editor $project -WangHome $env:WANG_HOME -Bundle $Bundle
    if (!$verified -or $Gui -cne $verified) { throw 'Expected the verified bundled GUI tree' }
    $run=New-BeRunCache
    try {
        $mirror=Join-Path $run.FullName 'engine'
        $app=Join-Path $mirror $projRel
        $state=[pscustomobject]@{
            Run=$run;Base=$engine;Mirror=$mirror;SourceGui=$verified;Manifest=(Join-Path $project 'wang.toml')
            Bundle=$Bundle;SourceProject=$project
            Pin=(Read-BeGuiPin ([IO.File]::ReadAllText("$project/wang.toml")) ([IO.File]::ReadAllText("$project/wang.lock")))
            Project=$app;Entry=(Join-Path $app $entryRel);Gui=[IO.Path]::GetFullPath('../gui',$app)
            Root=$(if($root -ceq $engine){$mirror}else{$app})
            Files=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
            Packages=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
            Dirs=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            Absent=[Collections.Generic.List[string]]::new()
            Count=0;Bytes=0L;Utf8=[Text.UTF8Encoding]::new($false,$true)
        }
        Copy-BeOverlayClosure $state $entry $project
        Assert-BeGuiOverlay $state
        return $state
    } catch { Close-BeRunCache $run;throw }
}

function Assert-BeGuiOverlay($Overlay) {
    if ((Get-BeBundledGuiRoot -Editor $Overlay.SourceProject -WangHome $env:WANG_HOME -Bundle $Overlay.Bundle) -cne $Overlay.SourceGui) {
        throw 'Verified GUI binding changed during compilation'
    }
    foreach ($meta in $Overlay.Absent) {
        if ([IO.Path]::Exists($meta) -or [IO.FileInfo]::new($meta).LinkTarget) { throw "GUI overlay metadata changed: $meta" }
    }
    $expected=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($record in $Overlay.Files.Values) {
        Assert-BeRuntimePath $record.File
        Assert-BeRuntimePath $record.Path
        if ((Get-BeRuntimeHash $record.File) -cne $record.Original -or
            (Get-BeRuntimeHash $record.Path) -cne $record.Shadow) { throw "GUI overlay input changed: $($record.File)" }
        $null=$expected.Add($record.Path)
    }
    $dirs=[Collections.Generic.Stack[string]]::new()
    $dirs.Push($Overlay.Mirror)
    while ($dirs.Count) {
        foreach ($path in [IO.Directory]::EnumerateFileSystemEntries($dirs.Pop())) {
            $flags=[IO.File]::GetAttributes($path)
            if ($flags -band [IO.FileAttributes]::ReparsePoint) { throw "Linked GUI overlay entry: $path" }
            if ($flags -band [IO.FileAttributes]::Directory) { $dirs.Push($path) }
            elseif (!$expected.Remove($path)) { throw "Unexpected GUI overlay file: $path" }
        }
    }
    if ($expected.Count) { throw 'Incomplete GUI overlay' }
}

function Close-BeGuiOverlay($Overlay) {
    if ($Overlay -and $Overlay.Run) {
        Close-BeRunCache $Overlay.Run
        $Overlay.Run=$null
    }
}
