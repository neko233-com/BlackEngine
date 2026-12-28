#requires -Version 7.7
# Only explicit enable prepares the pinned open-source evaluator.
[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('enable','disable','status','resolve','stage')][string]$Action,
      [Parameter(Mandatory)][string]$Project,[string]$Stage,[string]$Model)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$engine=Split-Path $PSScriptRoot
$root=(Get-Item -LiteralPath $Project -Force).FullName
$vendor='vendor/BlackEngine-Live2D'
$folder="$root/$vendor"
$package="$engine/packages/BlackEngine-Live2D"
$manifest="$root/wang.toml";$lockfile="$root/wang.lock"
$decl='live2d = { path = "vendor/BlackEngine-Live2D" }'
$receipt='be-live2d.json'
$files=@('wang.toml','src/Live2D.wang','src/Document.wang')
$utf8=[Text.UTF8Encoding]::new($false,$true)
function Assert-PlainPath([string]$Path){
    for($p=$Path;$p;$p=[IO.Path]::GetDirectoryName($p)){
        if(!$IsWindows -and $p -in '/tmp','/var','/etc'){continue}
        if([IO.Path]::Exists($p) -and [IO.File]::GetAttributes($p) -band [IO.FileAttributes]::ReparsePoint){throw "Linked Live2D path: $Path"}
    }
}
function Read-Text([string]$Path,[int]$Limit=262144){
    Assert-PlainPath $Path
    $item=Get-Item -LiteralPath $Path -Force
    if($item.PSIsContainer -or $item.LinkType -or $item.Length -gt $Limit -or (!$IsWindows -and $item.UnixStat.ItemType -ne 'File')){throw "Invalid Live2D file: $Path"}
    $utf8.GetString([IO.File]::ReadAllBytes($item.FullName))
}
function Set-Text([string]$Path,[string]$Text,$Previous){
    if($null -ne $Previous -and $Previous -ceq $Text){return}
    $temp="$Path.$([guid]::NewGuid().ToString('N')).tmp"
    try{
        [IO.File]::WriteAllText($temp,$Text,$utf8)
        if($null -ne $Previous -and (Read-Text $Path) -cne $Previous){throw "Concurrent edit: $Path"}
        [IO.File]::Move($temp,$Path,($null -ne $Previous))
    }finally{[IO.File]::Delete($temp)}
}
function Get-DesktopSources{
    # Keep FFI outside the WBC entry graph. The local desktop API is
    # relocatable and resolves only these reviewed, engine-owned sources.
    $actor=Read-Text "$package/src/Native.wang"
    $draw=Read-Text "$engine/src/graphics/Live2DGL.wang"
    return [ordered]@{
        'Native.wang'=$actor.Replace('import "Live2D.wang"','import "../src/Live2D.wang"')
        'Live2DGL.wang'=$draw.Replace('import "../../packages/BlackEngine-Live2D/src/Native.wang"','import "Native.wang"')
        'DesktopGL.wang'=(Read-Text "$engine/src/graphics/DesktopGL.wang")
    }
}
function Copy-Library([string]$Target,[switch]$Desktop){
    Assert-PlainPath $Target
    if([IO.Path]::Exists($Target)){throw "Refusing to replace existing Live2D folder: $Target"}
    [void][IO.Directory]::CreateDirectory("$Target/src")
    foreach($file in $files){
        $null=Read-Text "$package/$file" 4MB
        [IO.File]::Copy("$package/$file","$Target/$file")
    }
    if($Desktop){
        $null=[IO.Directory]::CreateDirectory("$Target/native")
        foreach($part in (Get-DesktopSources).GetEnumerator()){
            [IO.File]::WriteAllText("$Target/native/$($part.Key)",$part.Value,$utf8)
        }
    }
}
$upgrade=$null
function Read-Receipt {
    $info=(Read-Text "$folder/$receipt" 16KB) | ConvertFrom-Json -AsHashtable -DateKind String
    if($info['format'] -cne 'be.live2d/1' -or $info['model'] -isnot [string] -or $info['newLock'] -isnot [bool] -or
       $info['newTable'] -isnot [bool] -or $info['addedNewline'] -isnot [bool]){throw 'Invalid Live2D package receipt'}
    if($info.model -and $info.model -cnotmatch '\Aassets/(?:[^/]+/)*[^/]+\.model3\.json\z'){throw 'Invalid Live2D model path'}
    foreach($file in $files){
        $local=Read-Text "$folder/$file" 4MB
        if($local -cne (Read-Text "$package/$file" 4MB)){
            # Only an explicit enable may migrate the unmodified 0.4.8 source.
            $sha=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($utf8.GetBytes($local.Replace("`r`n","`n"))))
            if($file -ceq 'src/Live2D.wang' -and $sha -ceq 'd6b89b234e1607492794d1eccbceca1363bbce0af53b1aaa18dc7f4dc197e021'){
                if($Action -in 'enable','disable','status'){$script:upgrade=$local;continue}
                throw 'Run be package enable PROJECT live2d to upgrade the 0.4.8 library'
            }
            throw "Live2D package differs from the built-in library: $file"
        }
    }
    if($info['native']){
        foreach($part in (Get-DesktopSources).GetEnumerator()){
            if((Read-Text "$folder/native/$($part.Key)") -cne $part.Value){throw "Modified Live2D native library: $($part.Key)"}
        }
    }
    return $info
}
function Report([bool]$Enabled,[bool]$Changed,[string]$Binding){
    $result=[ordered]@{format='be.package-state/1';alias='live2d';defaultEnabled=$false;enabled=$Enabled;changed=$Changed;
        model=$Binding;coreBundled=$false;evaluator=($Enabled ? 'PurismCore' : '');dependency=($Enabled ? $vendor : '')}
    if($Action -eq 'resolve'){return $result}
    if($Action -ne 'stage'){$result|ConvertTo-Json -Compress}
}
function Remove-Owned([string]$Dir){
    foreach($file in $files+@($receipt)){[IO.File]::Delete("$Dir/$file")}
    if([IO.Directory]::Exists("$Dir/native")){
        foreach($file in 'Native.wang','Live2DGL.wang','DesktopGL.wang'){[IO.File]::Delete("$Dir/native/$file")}
        [IO.Directory]::Delete("$Dir/native")
    }
    if([IO.Directory]::Exists("$Dir/src")){[IO.Directory]::Delete("$Dir/src")}
    [IO.Directory]::Delete($Dir)
}
if($Model -and $Action -ne 'enable'){throw 'Use enable with --model'}
Assert-PlainPath $root
if($Action -in 'enable','disable','status'){
    $projectInfo=(Read-Text "$root/blackengine.project.json") | ConvertFrom-Json -AsHashtable -DateKind String
    if($projectInfo['format'] -cne 'blackengine.project/1'){throw 'Expected BlackEngine project'}
}
$mutex=[Threading.Mutex]::new($false,'be-live2d-'+[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($utf8.GetBytes($root.ToLowerInvariant()))))
$held=$false
try{
    try{$held=$mutex.WaitOne(15000)}catch [Threading.AbandonedMutexException]{$held=$true}
    if(!$held){throw 'Live2D project update in progress'}
    if(![IO.File]::Exists($manifest)){
        if($Action -eq 'enable'){throw 'Expected a project wang.toml'}
        Report $false $false '';return
    }
    $text=Read-Text $manifest
    $found=[regex]::Matches($text,'(?im)^[ \t]*["'']?live2d["'']?[ \t]*=[^\r\n]*')
    $managed=$found.Count -eq 1 -and $found[0].Value.Trim() -ceq $decl
    if(!$managed -and $Action -in 'resolve','stage'){Report $false $false '';return}
    if($found.Count -and !$managed){throw 'An independent live2d dependency already exists. Preserved it unchanged.'}
    if(!$managed -and $Action -ne 'enable'){Report $false $false '';return}
    if($text -match '\x00|\r(?!\n)|"""|''{3}|(?im)^\s*\[dependencies\.' -or $text -cnotmatch '(?m)^\[package\]'){throw 'Unsupported or ambiguous project manifest'}
    $deps=[regex]::Matches($text,'(?m)^\[dependencies\][ \t]*(?:#[^\r\n]*)?\r?$')
    if($deps.Count -gt 1){throw 'Duplicate dependencies table'}
    $nl=$text.Contains("`r`n") ? "`r`n" : "`n"
    $lock=if([IO.Path]::Exists($lockfile)){Read-Text $lockfile}
    if($null -ne $lock -and $lock -cnotmatch '\A\s*version\s*=\s*2\s*(?:\[\[packages\]\]|\z)'){throw 'Unsupported project lock'}
    $lockRow="[[packages]]${nl}name = `"live2d`"${nl}"
    $pins=[regex]::Matches("$lock",'(?m)^\[\[packages\]\]\r?\nname = "live2d"\r?\n(?=\s*(?:\[\[packages\]\]|\z))')
    if($managed){
        if($deps.Count -ne 1 -or $found[0].Index -lt $deps[0].Index -or
           $text.Substring($deps[0].Index+$deps[0].Length,$found[0].Index-$deps[0].Index-$deps[0].Length) -match '(?m)^\s*\[' -or
           $pins.Count -ne 1){throw 'Invalid managed Live2D declaration or lock'}
        $info=Read-Receipt
        if($Action -eq 'stage'){
            if(!$Stage){throw 'Expected a fresh player stage'}
            $stageRoot=(Get-Item -LiteralPath $Stage -Force).FullName
            if($stageRoot -eq $root){throw 'Cannot stage into project'}
            $targetManifest="$stageRoot/wang.toml"
            $content=if([IO.File]::Exists($targetManifest)){Read-Text $targetManifest}else{Read-Text "$engine/wang.toml"}
            if($content -cnotmatch '(?m)^\[dependencies\]' -or $content -match '(?im)^\s*live2d\s*='){throw 'Invalid Live2D staging manifest'}
            Copy-Library "$stageRoot/$vendor"
            [IO.File]::WriteAllText($targetManifest,$content.TrimEnd()+"`n$decl`n",$utf8)
            return
        }
        if($Action -eq 'enable' -and $upgrade -and !$Model){$Model=$info.model}
        if($Action -ne 'disable' -and !($Action -eq 'enable' -and $upgrade) -and (!$Model -or $Model -ceq $info.model)){
            if($Action -eq 'enable'){$null=& "$PSScriptRoot/live2d-runtime.ps1"}
            Report $true $false $info.model;return
        }
    }
    if($Action -eq 'enable' -and $Model){
        $null=& "$PSScriptRoot/live2d-asset.ps1" -Project $root -Asset $Model
    }
    if($Action -eq 'enable'){
        $null=& "$PSScriptRoot/live2d-runtime.ps1"
        if($managed){
            $prior=Read-Text "$folder/$receipt"
            if($upgrade){Set-Text "$folder/src/Live2D.wang" (Read-Text "$package/src/Live2D.wang" 4MB) $upgrade}
            $info.model=$Model
            Set-Text "$folder/$receipt" ($info|ConvertTo-Json -Compress) $prior
            Report $true $true $Model;return
        }
    }
    $scratch="$root/vendor/.be-live2d-$([guid]::NewGuid().ToString('N'))"
    Assert-PlainPath "$root/vendor"
    $added=$Action -eq 'enable'
    if($added){
        if([IO.Path]::Exists($folder) -or $pins.Count -or $lock -match '(?i)\bname\s*=\s*["'']live2d["'']'){throw 'Refusing to overwrite an existing Live2D folder or lock'}
        if([IO.File]::Exists("$root/Packages/manifest.json")){
            $plugins=(Read-Text "$root/Packages/manifest.json")|ConvertFrom-Json -AsHashtable
            if($plugins['packages'] -and $plugins.packages.Contains('live2d')){throw 'Plugin alias conflict: live2d'}
        }
        $info=[ordered]@{format='be.live2d/1';model=$Model;newTable=(!$deps.Count);newLock=($null -eq $lock);addedNewline=(!$text.EndsWith("`n"))}
        if($deps.Count){
            $at=$deps[0].Index+$deps[0].Length
            if($at -lt $text.Length){$newText=$text.Insert($at+1,$decl+$nl)}
            else{$newText=$text+$nl+$decl+$nl}
        }else{$newText=$text+($info.addedNewline ? $nl : '')+'[dependencies]'+$nl+$decl+$nl}
        # Append without normalizing any pre-existing bytes. Remember only
        # the separator we inserted, never the user's lockfile contents.
        $info.lockSeparator=if($null -eq $lock -or $lock.EndsWith("`n")){1}else{2}
        $newLock=if($null -eq $lock){"version = 2$nl$nl$lockRow"}else{$lock+($nl*$info.lockSeparator)+$lockRow}
        try{
            $info.native=$true
            Copy-Library $scratch -Desktop
            [IO.File]::WriteAllText("$scratch/$receipt",($info|ConvertTo-Json -Compress),$utf8)
            [IO.Directory]::Move($scratch,$folder)
        }finally{if([IO.Directory]::Exists($scratch)){Remove-Owned $scratch}}
    }else{
        $expected=if($info['native']){4}else{3}
        if([IO.Directory]::GetFileSystemEntries($folder).Length -ne $expected -or [IO.Directory]::GetFileSystemEntries("$folder/src").Length -ne 2 -or
           ($info['native'] -and [IO.Directory]::GetFileSystemEntries("$folder/native").Length -ne 3)){
            throw 'Preserved unexpected files in Live2D vendor folder'
        }
        $newText=[regex]::Replace($text,'(?m)^[ \t]*'+[regex]::Escape($decl)+'[ \t]*(?:\r?\n|\z)','')
        if($newText.EndsWith('[dependencies]'+$nl)){
            if($info.newTable){$newText=$newText.Substring(0,$newText.Length-14-$nl.Length)}
            if($info.addedNewline -and $newText.EndsWith($nl)){$newText=$newText.Substring(0,$newText.Length-$nl.Length)}
        }
        $separator=if($info['lockSeparator'] -eq 2){$nl+$nl}else{$nl}
        $start=$pins[0].Index
        if($lock.Substring(0,$start).EndsWith($separator)){$start-=$separator.Length}
        $newLock=$lock.Remove($start,$pins[0].Index+$pins[0].Length-$start)
        if($info.newLock -and $newLock.Trim() -ceq 'version = 2'){$newLock=$null}
        [IO.Directory]::Move($folder,$scratch)
    }
    try{
        if($null -ne $newLock){Set-Text $lockfile $newLock $lock}
        elseif((Read-Text $lockfile) -ceq $lock){[IO.File]::Delete($lockfile)}
        else{throw 'Concurrent edit to wang.lock'}
        Set-Text $manifest $newText $text
    }catch{
        if($added){[IO.Directory]::Move($folder,$scratch);Remove-Owned $scratch}
        else{[IO.Directory]::Move($scratch,$folder)}
        if($null -eq $lock){if([IO.File]::Exists($lockfile) -and (Read-Text $lockfile) -ceq $newLock){[IO.File]::Delete($lockfile)}}
        elseif($null -eq $newLock -or (Read-Text $lockfile) -ceq $newLock){Set-Text $lockfile $lock $newLock}
        throw
    }
    if(!$added){Remove-Owned $scratch}
    Report $added $true $Model
}finally{if($held){$mutex.ReleaseMutex()};$mutex.Dispose()}
