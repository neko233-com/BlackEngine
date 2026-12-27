#requires -Version 7.5
# A local, fixed regional release. No runtime toggles, hooks or user detection.
param([Parameter(Mandatory)][ValidateSet('check','stage','resolve')][string]$Action,
    [Parameter(Mandatory)][string]$Project,[Parameter(Mandatory)][string]$Profile,[string]$Output)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/player-boundary.ps1"
$directories=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
function Assert-AuditName([string]$Name){
    if(!$Name -or $Name.Length -gt 255 -or $Name -match '[\p{Cc}<>:"/\\|?*]|[. ]\z' -or
        $Name.Split('.')[0].Trim() -match '\A(con|aux|nul|prn|conin\$|conout\$|(?:com|lpt)[0-9¹²³])\z'){
        throw "Unsafe audit path component $Name"
    }
}
function Get-AuditInput([string]$Relative,[bool]$Directory=$false){
    $cursor=$root
    foreach($part in $Relative.Split('/')){
        Assert-AuditName $part
        # Get-Item may echo the caller's spelling on a case-insensitive volume.
        if(!$directories.ContainsKey($cursor)){
            $entries=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            foreach($full in [IO.Directory]::EnumerateFileSystemEntries($cursor)){
                [void]$entries.Add([IO.Path]::GetFileName($full))
            }
            $directories.Add($cursor,$entries)
        }
        if(!$directories[$cursor].Contains($part)){throw "Missing or case mismatch for audit path $Relative"}
        $item=Get-Item -LiteralPath ([IO.Path]::Combine($cursor,$part)) -Force
        if($item.Name -cne $part -or $item.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Linked or ambiguous audit path $Relative"}
        $cursor=$item.FullName
    }
    if($item.PSIsContainer -ne $Directory -or (!$Directory -and ($item.Length -le 0 -or $item.LinkType))){
        throw "Invalid or linked audit file $Relative"
    }
    if(!$Directory){Assert-BePlayerInput $cursor}
    $item
}
function Assert-AuditRoot([string]$Path){
    $dir=Get-Item -LiteralPath $Path -Force
    if(!$dir.PSIsContainer){throw 'Expected a directory'}
    while($dir){
        if($dir.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked directory in audit root'}
        $dir=$dir.Parent
    }
}
if($Profile -cnotmatch '\A[a-z][a-z0-9_-]{0,31}/[a-z][a-z0-9_-]{0,31}\z'){throw 'Expected region/vendor'}
$region,$vendor=$Profile.Split('/')
Assert-AuditName $region
Assert-AuditName $vendor
Assert-AuditRoot $Project
$root=(Get-Item -LiteralPath $Project).FullName.TrimEnd('\','/')
$null=Get-AuditInput 'blackengine.project.json'
$meta=Get-AuditInput "audit/$Profile.json"
if($meta.Length -gt 4MB){throw 'Oversized profile'}
$doc=[Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText($meta.FullName,[Text.UTF8Encoding]::new($false,$true)))
try {
    $keys=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach($p in $doc.RootElement.EnumerateObject()){
        if($p.Name -cnotin 'format','source','enabled','files','folders' -or !$keys.Add($p.Name)){throw "Duplicate or unknown audit field $($p.Name)"}
    }
    $spec=$doc.RootElement.GetRawText()|ConvertFrom-Json -AsHashtable -NoEnumerate -DateKind String -Depth 4
} finally {$doc.Dispose()}
if($spec['format'] -isnot [string] -or $spec['format'] -cne 'blackengine.audit/1' -or $spec['enabled'] -isnot [bool] -or !$spec.enabled){
    throw 'Explicitly selected profile is disabled or invalid'
}
$prefix=''
if($spec.Contains('source')){
    if($spec.source -isnot [string] -or $spec.source -cnotin 'profile','adjacent'){throw 'Invalid audit source'}
    if($spec.source -ceq 'profile'){$prefix="audit/$Profile/"}
}
$names=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
function Add-AuditSource([string]$Path){
    if($Path.Length -gt 4090 -or [IO.Path]::GetFileName($Path).Length -gt 249 -or $Path -cnotmatch '\Aassets/(?:[^/]+/)*[^/]+\.[a-zA-Z0-9]{1,12}\z' -or
       $Path -match '_audit\.[^.]+\z' -or !$names.Add($Path) -or $names.Count -gt 65536){throw "Invalid or duplicate audit source $Path"}
}
foreach($kind in 'files','folders'){
    if(!$spec.Contains($kind)){continue}
    if($spec[$kind] -isnot [array]){throw "Expected array for $kind"}
    foreach($path in $spec[$kind]){
        if($path -isnot [string] -or $path -cnotmatch '\Aassets(?:/|\z)' -or $path.Length -gt 4090){throw 'Expected relative assets path'}
        if(Test-BeEditorPath $path){throw "Editor-only audit input: $path"}
        if($kind -eq 'files'){Add-AuditSource $path;continue}
        $null=Get-AuditInput $path $true
        $queue=[Collections.Generic.Queue[string]]::new()
        $queue.Enqueue($path)
        $before=$names.Count
        while($queue.Count){
            $folder=$queue.Dequeue()
            foreach($file in Get-ChildItem -LiteralPath "$root/$folder" -Force){
                $relative="$folder/$($file.Name)"
                if(Test-BeEditorPath $relative){continue}
                if($file.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked audit folder entry'}
                if($file.Name.EndsWith('~',[StringComparison]::Ordinal)){continue}
                if($file.PSIsContainer){$queue.Enqueue($relative);continue}
                if($file.Name -match '_audit\.[^.]+\z'){continue}
                if($file.Extension -in '.sp','.atlas','.skel','.bytes','.png','.bmp','.jpg','.jpeg','.webp','.gif','.tga','.ktx','.ktx2','.svg','.avif','.psd','.spine','.json','.txt'){
                    Add-AuditSource $relative
                }
            }
        }
        if($names.Count -eq $before){throw "Empty audit folder $path"}
    }
}
if(!$names.Count){throw 'Empty audit selection'}
$paths=[string[]]@($names)
[Array]::Sort($paths,[StringComparer]::Ordinal)
$rows=[Collections.Generic.List[object]]::new()
$lines=[Text.StringBuilder]::new()
[void]$lines.Append("BEAUDIT1`t$region`t$vendor`n")
foreach($name in $paths){
    $file=Get-AuditInput $name
    $variant=$name.Insert($name.LastIndexOf('.'),'_audit')
    $alt=Get-AuditInput "$prefix$variant"
    $rows.Add([pscustomobject]@{original=$name;variant=$variant;source=$file.FullName;replacement=$alt.FullName;bytes=$alt.Length;sha256=(Get-FileHash -LiteralPath $alt.FullName).Hash.ToLowerInvariant()})
    [void]$lines.Append("$name`t$variant`n")
}
$body=$lines.ToString()
if([Text.Encoding]::UTF8.GetByteCount($body) -gt 16MB){throw 'Oversized audit mapping'}
# A Spine text atlas names one page at the beginning of each block.
# Never rewrite an artist's bytes or leave the staged set pointing at original pages.
$targets=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach($row in $rows){[void]$targets.Add($row.variant)}
foreach($row in $rows){
    if($row.original -notmatch '\.atlas(?:\.txt)?\z'){continue}
    if($row.bytes -gt 8MB){throw 'Oversized Spine atlas'}
    $folder=$row.variant.Substring(0,$row.variant.LastIndexOf('/')+1)
    $next=$true
    $pages=0
    $reader=[IO.StreamReader]::new($row.replacement,[Text.UTF8Encoding]::new($false,$true),$false)
    try {
        while($null -ne ($line=$reader.ReadLine())){
            if(!$line.Trim()){$next=$true;continue}
            if(!$next){continue}
            $next=$false
            if(!$targets.Contains($folder+$line.Trim())){throw "Atlas page missing or not an audit variant in $($row.variant)"}
            $pages++
        }
    } finally {$reader.Dispose()}
    if(!$pages){throw "Empty atlas $($row.variant)"}
}
if($Action -eq 'resolve'){return $rows.ToArray()}
if($Action -eq 'stage'){
    if(!$Output){throw 'Expected new stage directory'}
    $dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output).TrimEnd('\','/')
    $parent=Split-Path $dest
    Assert-AuditRoot $parent
    Assert-AuditName ([IO.Path]::GetFileName($dest))
    $rootPrefix=$root+[IO.Path]::DirectorySeparatorChar
    if([IO.Path]::Exists($dest) -or $dest.StartsWith($rootPrefix,[StringComparison]::OrdinalIgnoreCase)){throw 'Expected a new output outside the project'}
    $tmp=[IO.Directory]::CreateDirectory("$parent/.be-audit-$([guid]::NewGuid().ToString('N'))").FullName
    $marker=Join-Path $tmp '.be-audit-stage'
    [IO.File]::WriteAllText($marker,'pending')
    try {
        foreach($r in $rows){
            $to=Join-Path $tmp $r.variant
            [void][IO.Directory]::CreateDirectory((Split-Path $to))
            [IO.File]::Copy($r.replacement,$to,$false)
            if((Get-FileHash -LiteralPath $to).Hash -ne $r.sha256){throw 'Audit asset changed while staging'}
        }
        [IO.File]::WriteAllText("$tmp/audit.tsv",$body)
        [IO.File]::WriteAllText("$tmp/audit-hashes.json",($rows|Select-Object variant,sha256,bytes|ConvertTo-Json -AsArray -Compress))
        [IO.File]::Delete($marker)
        [IO.Directory]::Move($tmp,$dest)
    } catch {
        if([IO.File]::Exists($marker) -and [IO.Path]::GetDirectoryName($tmp) -eq $parent -and [IO.Path]::GetFileName($tmp) -match '^\.be-audit-[a-f0-9]{32}$'){
            Remove-Item -LiteralPath $tmp -Recurse -Force
        }
        throw
    }
}
[ordered]@{enabled=$true;profile=$Profile;count=$rows.Count;action=$Action;assets=@($rows|Select-Object original,variant,sha256,bytes)}|ConvertTo-Json -Depth 4 -Compress
