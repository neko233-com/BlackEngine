#requires -Version 7.5
# Additional compatibility check for trusted local gameplay, not a sandbox.
using namespace System.Security.Cryptography
using namespace System.Collections.Generic
param([Parameter(Mandatory)][string]$Source,[switch]$DigestOnly,[string]$PackageRoot)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$base=Get-Item -LiteralPath $Source -Force
if (!$base.PSIsContainer -or $base.LinkType) { throw 'Expected a local source directory' }
$pending=[Stack[IO.DirectoryInfo]]::new()
$pending.Push($base)
$files=[SortedDictionary[string,IO.FileInfo]]::new([StringComparer]::Ordinal)
$size=0L
$count=0
while ($pending.Count) {
    foreach ($child in $pending.Pop().EnumerateFileSystemInfos()) {
        $count++
        if ($count -gt 4096) { throw 'Too many gameplay source entries' }
        if ($child.Attributes -band [IO.FileAttributes]::ReparsePoint -or (Get-Item -Force -LiteralPath $child.FullName).LinkType) {
            throw "Linked source: $($child.Name)"
        }
        if ($child -is [IO.DirectoryInfo]) {
            # Match stage-game's runtime-only source tree.
            if ($child.Name.TrimEnd(' ','.') -ine 'Editor') { $pending.Push($child) }
            continue
        }
        if ($child.Extension -cne '.wang') { continue }
        $name=[IO.Path]::GetRelativePath($base.FullName,$child.FullName).Replace('\','/')
        $size+=$child.Length
        if ($name -cmatch '[\x00-\x1f]' -or $child.Length -gt 2097152 -or $size -gt 8388608) { throw 'Oversize or invalid gameplay source' }
        $files.Add($name,$child)
    }
}
if (!$files.ContainsKey('gameplay.wang') -and !$files.ContainsKey('GamePlay.wang')) { throw 'No gameplay entry in source root' }
$fw=$null
$generated=$null
if ($PackageRoot) {
    $root=(Get-Item -LiteralPath $PackageRoot -Force).FullName
    $relative=[IO.Path]::GetRelativePath($root,$base.FullName).Replace('\','/')
    if ($relative -cnotin 'src','src/project') { throw 'Reload source does not belong to package root' }
    $fw=& "$PSScriptRoot/stage-framework.ps1" -Project $root -Snapshot
    if ($relative -ceq 'src' -and ($files.ContainsKey('damage_binding.wang') -or [IO.Path]::Exists("$root/assets/damage.prefab"))) {
        $generated=& "$PSScriptRoot/stage-damage-prefab.ps1" -Project $root -SourceDirectory $base.FullName -RequireBinding
    }
}
$utf=[Text.UTF8Encoding]::new($false,$true)
function Sha([byte[]]$Bytes) { [Convert]::ToHexStringLower([SHA256]::HashData($Bytes)) }
$tree=[Text.StringBuilder]::new()
$shape=[Text.StringBuilder]::new('BE-game-schema/1')
# Match the whole class before omitting any methods. Only named fields,
# ordinary instance methods and the template's data types are supported.
$id='[a-zA-Z_][a-zA-Z0-9_]*'
$typeName="(?!(?:List|Map|bytes|json|any|void|handle|Handle|fn)\b)$id"
$atom="$typeName(?:\.$typeName)?"
$dataType=$atom
for ($i=0;$i -lt 4;$i++) { $dataType="(?:$atom|List\s*<\s*$dataType\s*>)" }
$named="$id\s*:\s*$dataType"
$signature="(?:pub\s+)?fn\s+$id\s*\(\s*(?:$named(?:\s*,\s*$named)*\s*)?\)(?:\s*->\s*$dataType)?"
# A .NET balancing group pairs only braces inside this method. The first
# unmatched close terminates it, so any subsequent field remains visible.
$body='\{(?>[^{}]+|\{(?<block>)|\}(?<-block>))*(?(block)(?!))\}'
$timeout=[TimeSpan]::FromSeconds(2)
$classesPattern=[regex]::new("\bclass\s+$id\s*\{(?>\s+|$named\s*;|(?<method>$signature\s*$body))*\}",'CultureInvariant',$timeout)
function Get-PlayerLayoutText([byte[]]$Snapshot) {
    # Only the compiler distinguishes attributes from string/comment text.
    # Parse the exact bounded snapshot used by the source digest, not the
    # (possibly changing) project file. Never run project hooks here.
    . "$PSScriptRoot/wang.ps1"
    $compiler=Get-Wang
    $run=New-BeRunCache
    try {
        $inputPath=Join-Path $run.FullName 'layout.wang'
        [IO.File]::WriteAllBytes($inputPath,$Snapshot)
        $lines=Invoke-BeProcess $compiler @('ast',$inputPath,'--json','--strip-editor') 90 -SlotWaitSeconds 30
        $doc=[Text.Json.JsonDocument]::Parse([string]($lines -join [char]10))
        try {
            $r=$doc.RootElement
            if ($r.GetProperty('format').GetString() -cne 'wang-ast/1' -or !$r.GetProperty('ok').GetBoolean()) {
                throw 'Expected a Wang player AST for the gameplay layout'
            }
            return $r.GetProperty('source').GetProperty('player_text').GetString()
        } finally { $doc.Dispose() }
    } finally { Close-BeRunCache $run }
}
function Add-Source([string]$Name,[byte[]]$Bytes,[string]$Directory,[switch]$Dependency) {
    [void]$tree.Append($Name).Append(':').Append((Sha $Bytes)).Append([char]10)
    if ($DigestOnly) { return }
    # The engine-owned logger has only ephemeral output state. Pin its entire
    # contents in the layout so a replacement always requires a new session.
    if (!$Dependency -and $Name -ceq 'Logger.wang') {
        $canonical="$PSScriptRoot/../src/core/Logger.wang"
        if ([IO.File]::Exists($canonical) -and (Sha $Bytes) -ceq (Sha ([IO.File]::ReadAllBytes($canonical)))) {
            [void]$shape.Append('logger:').Append((Sha $Bytes)).Append([char]10)
            return
        }
    }
    $text=$utf.GetString($bytes).TrimStart([char]0xfeff)
    if ($text.Contains('@') -and $text.Contains('Editor')) {
        $text=(Get-PlayerLayoutText $Bytes).TrimStart([char]0xfeff)
    }
    # Only simple data classes and ordinary literals. No native handles or tasks
    # that could outlive their originating module. Wang is still type checked.
    $pattern='(?s:\b[rb](?<h>#*)"[\s\S]*?"\k<h>)|//[^\n]*|/\*(?>[^*]+|\*(?!/))*\*/|"(?:[^"\\]|\\.)*"|/\*|"'
    $clean=[regex]::Replace($text,$pattern,[Text.RegularExpressions.MatchEvaluator]{
        param($m)
        $v=$m.Value
        if ($v.StartsWith('//')) { return ' ' }
        if ($v.StartsWith('/*') -and $v.Length -ge 4 -and !$v.Substring(2).Contains('/*')) { return ' ' }
        if ($v.Length -ge 2 -and ($v[0] -ceq 'r' -or $v[0] -ceq 'b') -and $v.Contains('"')) { return '""' }
        if ($v.Length -lt 2 -or !$v.StartsWith('"')) {
            throw "Unsupported literal or comment in reload source: $Name"
        }
        return $v
    },'CultureInvariant',$timeout)
    $plain=[regex]::Replace($clean,'"(?:[^"\\]|\\.)*"','""')
    if ($plain -cmatch '\b(?:extern|ptr|Ptr|unsafe|async|await|task|Task|Thread|thread|channel|Channel|spawn|hot|interface|enum|struct|type)\b') {
        throw "Unsupported reload construct in $Name : $($Matches[0])"
    }
    # A function-local var can start in column zero. Conversely, indentation
    # or a preceding declaration must not hide a mutable module global.
    $closers=@{'{'='}';'('=')';'['=']'}
    $nesting=[Stack[string]]::new()
    $braces=0
    $tokens='[{}()\[\]]|\bvar\b|\bclass\b'
    # Bound the MatchCollection before allocating one object per delimiter.
    if ([regex]::Count($plain,$tokens) -gt 131072) { throw "Excessive reload tokens: $Name" }
    foreach ($token in [regex]::Matches($plain,$tokens)) {
        $symbol=$token.Value
        if ($symbol -ceq 'var') {
            if (!$braces) { throw "Mutable reload global in $Name" }
        } elseif ($symbol -ceq 'class') {
            if ($nesting.Count) { throw "Unsupported reload class: $Name" }
        } elseif ($closers.ContainsKey($symbol)) {
            if ($nesting.Count -ge 128) { throw "Excessive reload nesting: $Name" }
            $nesting.Push($closers[$symbol])
            if ($symbol -ceq '{') { $braces++ }
        } else {
            if (!$nesting.Count -or $nesting.Pop() -cne $symbol) { throw "Unbalanced reload source: $Name" }
            if ($symbol -ceq '}') { $braces-- }
        }
    }
    if ($nesting.Count) { throw "Unbalanced reload source: $Name" }
    [void]$shape.Append('file:').Append($Name).Append([char]10)

    $imports=[regex]::Matches($clean,'(?m)^[ \t]*import\s+(?:"(?<path>[a-zA-Z0-9_./-]+\.wang)"|(?<lib>[a-zA-Z0-9_]+))(?:\s+as\s+[a-zA-Z0-9_]+)?\s*;','CultureInvariant',$timeout)
    if ($imports.Count -ne [regex]::Matches($plain,'\bimport\b').Count) { throw "Unsupported reload import: $Name" }
    foreach ($m in $imports) {
        $rel=$m.Groups['path'].Value
        if ($rel) {
            $target=[IO.Path]::GetFullPath($rel,$Directory)
            if ($Dependency) {
                $local=[IO.Path]::GetRelativePath($fw.Root,$target)
                if ($fw.Files.Keys -cnotcontains $local) { throw "Reload import outside framework sources: $rel" }
            } else {
                $local=[IO.Path]::GetRelativePath($base.FullName,$target).Replace('\','/')
                if (!$files.ContainsKey($local)) { throw "Reload import outside project sources: $rel" }
            }
        } elseif ($m.Groups['lib'].Value -ceq 'fw') {
            if ($Dependency -or !$fw) { throw 'Unsupported package for live code: fw requires an installed project copy and cannot import itself' }
        } elseif ($m.Groups['lib'].Value -cnotin 'fs','datetime','cron','binary') {
            throw "Unsupported package for live code: $($m.Groups['lib'].Value) in $Name"
        }
        [void]$shape.Append($m.Value.Trim()).Append([char]10)
    }
    $classes=$classesPattern.Matches($plain)
    if ($classes.Count -ne [regex]::Matches($plain,'\bclass\b').Count) { throw "Unsupported reload class: $Name" }
    foreach ($m in $classes) {
        $layout=[Text.StringBuilder]::new()
        $start=$m.Index
        foreach ($method in $m.Groups['method'].Captures) {
            [void]$layout.Append($plain,$start,($method.Index-$start))
            $start=$method.Index+$method.Length
        }
        [void]$layout.Append($plain,$start,($m.Index+$m.Length-$start))
        [void]$shape.Append([regex]::Replace($layout.ToString(),'\s+',' ')).Append([char]10)
    }
}
foreach ($pair in $files.GetEnumerator()) {
    $bytes=[IO.File]::ReadAllBytes($pair.Value.FullName)
    if ($bytes.Length -ne $pair.Value.Length) { throw 'Gameplay changed while reading' }
    if ($pair.Key -ceq 'damage_binding.wang') {
        # Project snapshot uses effective source; a fresh stage must match it
        # byte-for-byte. Do not transplant a pool with obsolete creation data.
        if ($null -ne $generated) { $bytes=$utf.GetBytes($generated) }
        [void]$shape.Append('binding:').Append((Sha $bytes)).Append([char]10)
    }
    Add-Source $pair.Key $bytes $pair.Value.DirectoryName
}
$fileCount=$files.Count
if ($fw) {
    # Project and dependency paths are distinct namespaces. The version comes
    # from the normalized package metadata, not platform-specific TOML bytes.
    $header='package:fw:'+$fw.Version
    [void]$tree.Append($header).Append([char]10)
    [void]$shape.Append($header).Append([char]10)
    $names=[string[]]$fw.Files.Keys
    [array]::Sort($names,[StringComparer]::Ordinal)
    foreach ($name in $names) {
        Add-Source "fw/$name" $fw.Files[$name] $fw.Root -Dependency
    }
    $fileCount+=$names.Length
}
$result=[ordered]@{Digest=(Sha $utf.GetBytes($tree.ToString()));Files=$fileCount}
if (!$DigestOnly) { $result.Schema=Sha $utf.GetBytes($shape.ToString()) }
$result
