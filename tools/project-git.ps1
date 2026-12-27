#requires -Version 7.7
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Status','Diff','Preview','Resolve','Stage','Commit','Fetch','Merge','Push')][string]$Action,
    [Parameter(Mandatory)][string]$Project,
    [string]$Path,[string]$Ref,[string]$Message,[string]$Expected,
    [ValidateSet('ours','theirs','result')][string]$Choice,
    [string]$ResultPath,[switch]$TemporaryResult
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
. "$PSScriptRoot/project-git-excel.ps1"
$git=(Get-Command git -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$root=Get-Item -LiteralPath $Project -Force
if(!$root.PSIsContainer -or $root.LinkType -or ![IO.File]::Exists((Join-Path $root.FullName 'blackengine.project.json'))){
    throw 'Expected a BlackEngine project directory'
}
$strictUtf8=[Text.UTF8Encoding]::new($false,$true)
$utf8=[Text.UTF8Encoding]::new($false)

function Invoke-ProjectGit([string[]]$Argv,[int[]]$Allowed=@(0),[int]$Timeout=20){
    $start=[Diagnostics.ProcessStartInfo]::new()
    $start.FileName=$git
    $start.WorkingDirectory=$root.FullName
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.RedirectStandardInput=$true
    $start.RedirectStandardOutput=$true
    $start.RedirectStandardError=$true
    $start.Environment['GIT_TERMINAL_PROMPT']='0'
    foreach($item in @('--no-pager','--literal-pathspecs','-c','core.fsmonitor=false')+$Argv){$start.ArgumentList.Add($item)}
    $child=[Diagnostics.Process]::Start($start)
    $raw=[IO.MemoryStream]::new()
    try{
        $child.StandardInput.Close()
        $output=$child.StandardOutput.BaseStream.CopyToAsync($raw)
        $err=$child.StandardError.ReadToEndAsync()
        if(!$child.WaitForExit($Timeout*1000) -or !$output.Wait(5000) -or !$err.Wait(5000)){
            throw "Git $($Argv[0]) exceeded its time limit"
        }
        if($child.ExitCode -notin $Allowed){
            $diagnostic=$err.Result.Trim() -replace '(https?://)[^/@\s]+@','$1[redacted]@'
            if($diagnostic.Length -gt 1000){$diagnostic=$diagnostic.Substring(0,1000)}
            throw "Git $($Argv[0]) failed ($($child.ExitCode)). $diagnostic"
        }
        return @{code=$child.ExitCode;raw=$raw.ToArray()}
    }finally{
        if(!$child.HasExited){$child.Kill($true)}
        $child.Dispose()
        $raw.Dispose()
    }
}

function GitText([string[]]$Argv,[int[]]$Allowed=@(0),[int]$Timeout=20){
    $utf8.GetString((Invoke-ProjectGit $Argv $Allowed $Timeout).raw)
}

$top=GitText @('rev-parse','--show-toplevel')
if([IO.Path]::GetFullPath($top.Trim()) -cne [IO.Path]::GetFullPath($root.FullName)){
    throw 'Open the project at its Git repository root'
}
$cleanup=''
if($TemporaryResult){
    if($Action -cne 'Resolve' -or $Choice -cne 'result' -or $Expected -cnotmatch '\A[a-f0-9]{64}\z' -or !$ResultPath){
        throw 'Expected an Editor-owned merge input'
    }
    $gitDirectory=Get-Item -LiteralPath (Join-Path $root.FullName '.git') -Force
    $owned=Join-Path $gitDirectory.FullName "blackengine-result-$Expected.tmp"
    if(!$gitDirectory.PSIsContainer -or $gitDirectory.LinkType -or
        ($gitDirectory.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        [IO.Path]::GetFullPath($ResultPath) -cne [IO.Path]::GetFullPath($owned)){
        throw 'Editor merge input is outside its own repository storage'
    }
    $cleanup=$owned
}

function ProjectPath([string]$Name){
    if(!$Name -or $Name.Length -gt 900 -or $Name -cmatch '[\\:\x00-\x1f\x7f]' -or $Name.StartsWith('/') -or
       @($Name.Split('/') | Where-Object {$_ -eq '' -or $_ -eq '.' -or $_ -eq '..' -or $_ -ieq '.git'}).Count){
        throw 'Expected a literal relative project path'
    }
    $walk=$root.FullName
    foreach($part in $Name.Split('/')){
        $walk=Join-Path $walk $part
        $item=Get-Item -LiteralPath $walk -Force -ErrorAction SilentlyContinue
        if($item -and ($item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint))){
            throw 'Git merge panel cannot edit a path through a link'
        }
    }
    return $walk
}

function Conflicts([string]$Only){
    $argsForGit=@('ls-files','--unmerged','-z')
    if($Only){$argsForGit+=@('--',$Only)}
    $files=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach($row in (GitText $argsForGit).Split([char]0,[StringSplitOptions]::RemoveEmptyEntries)){
        $tab=$row.IndexOf([char]9)
        if($tab -lt 0 -or $row.Substring(0,$tab) -cnotmatch '\A([0-7]{6}) ([0-9a-f]{40}|[0-9a-f]{64}) ([123])\z'){
            throw 'Malformed Git conflict entry'
        }
        $name=$row.Substring($tab+1)
        if(!$files.ContainsKey($name)){$files[$name]=[ordered]@{path=$name; stages=@{}}}
        $files[$name].stages[[int]$Matches[3]]=[ordered]@{mode=$Matches[1];blob=$Matches[2]}
    }
    foreach($name in $files.Keys){
        $item=$files[$name]
        $identity= foreach($i in 1..3){$stage=$item.stages[$i]; if($stage){"$i $($stage.mode) $($stage.blob)"}}
        $working=''
        if($Only){
            $file=ProjectPath $name
            if([IO.File]::Exists($file)){$working=(Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash}
        }
        $item.token=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($utf8.GetBytes($name+"`n"+$working+"`n"+($identity -join "`n"))))
        $item
    }
}

function Read-Blob($Stage,[int]$Limit){
    if(!$Stage){return $null}
    if($Stage.mode -cnotin '100644','100755'){return $null}
    $size=(GitText @('cat-file','-s',$Stage.blob)).Trim()
    if($size -cnotmatch '\A[0-9]{1,18}\z' -or [long]$size -gt $Limit){return $null}
    return ,(Invoke-ProjectGit @('cat-file','blob',$Stage.blob)).raw
}

function Text-Blob([byte[]]$Bytes){
    if($null -eq $Bytes -or $Bytes.Length -gt 262144 -or [Array]::IndexOf($Bytes,[byte]0) -ge 0){return $null}
    try{return $strictUtf8.GetString($Bytes)}catch{return $null}
}

function Audio-Track([byte[]]$Bytes){
    if(!$Bytes -or $Bytes.Length -lt 44 -or [Text.Encoding]::ASCII.GetString($Bytes,0,4) -cne 'RIFF' -or
       [Text.Encoding]::ASCII.GetString($Bytes,8,4) -cne 'WAVE'){return $null}
    $format=0;$channels=0;$rate=0;$bits=0;$start=0;$size=0
    for($offset=12;$offset+8 -le $Bytes.Length;){
        $id=[Text.Encoding]::ASCII.GetString($Bytes,$offset,4)
        $count=[BitConverter]::ToUInt32($Bytes,$offset+4)
        $body=$offset+8
        if($count -gt $Bytes.Length-$body){return $null}
        if($id -ceq 'fmt ' -and $count -ge 16){
            $format=[BitConverter]::ToUInt16($Bytes,$body);$channels=[BitConverter]::ToUInt16($Bytes,$body+2)
            $rate=[BitConverter]::ToUInt32($Bytes,$body+4);$bits=[BitConverter]::ToUInt16($Bytes,$body+14)
        }
        if($id -ceq 'data'){$start=$body;$size=$count;break}
        $offset=$body+$count+($count%2)
    }
    if($format -ne 1 -or $bits -ne 16 -or $channels -notin 1,2 -or $rate -lt 1 -or !$start){return $null}
    $frames=[long][Math]::Floor($size/($channels*2))
    if($frames -lt 1){return $null}
    $peaks=foreach($side in 0..($channels-1)){
        $row=foreach($bucket in 0..159){
            $first=[long][Math]::Floor($bucket*$frames/160);$end=[long][Math]::Max($first+1,[Math]::Floor(($bucket+1)*$frames/160))
            $stride=[long][Math]::Max(1,[Math]::Floor(($end-$first)/96));$peak=0
            for($at=$first;$at -lt $end -and $at -lt $frames;$at+=$stride){
                $peak=[Math]::Max($peak,[Math]::Abs([int][BitConverter]::ToInt16($Bytes,[int]($start+($at*$channels+$side)*2))))
            }
            $peak
        }
        ,@($row)
    }
    return [ordered]@{rate=$rate;channels=$channels;durationMs=[long]($frames*1000/$rate);peaks=@($peaks)}
}

function Preview-Audio([byte[]]$Bytes,[string]$Extension){
    if(!$Bytes){return $null}
    if($Extension -ceq '.wav'){return Audio-Track $Bytes}
    $ffmpeg=Get-Command ffmpeg -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if(!$ffmpeg -and !$IsMacOS){return $null}
    $run=New-BeRunCache
    try{
        $inputFile=Join-Path $run.FullName ("input"+$Extension)
        $wave=Join-Path $run.FullName 'preview.wav'
        [IO.File]::WriteAllBytes($inputFile,$Bytes)
        if($ffmpeg){
            $null=Invoke-BeProcess $ffmpeg.Source @('-nostdin','-v','error','-i',$inputFile,'-t','180','-ac','2','-ar','12000','-c:a','pcm_s16le',$wave) 20 -SlotWaitSeconds 2
        }else{
            $info=(Invoke-BeProcess /usr/bin/afinfo @($inputFile) 8 -SlotWaitSeconds 2) -join "`n"
            if($info -notmatch '(?im)^estimated duration:\s*([0-9.]+)\s*sec' -or
               [double]::Parse($Matches[1],[Globalization.CultureInfo]::InvariantCulture) -gt 180){return $null}
            $null=Invoke-BeProcess /usr/bin/afconvert @('-f','WAVE','-d','LEI16@12000','-c','2',$inputFile,$wave) 20 -SlotWaitSeconds 2
        }
        $file=Get-Item -LiteralPath $wave
        if($file.Length -gt 9437184){return $null}
        return Audio-Track ([IO.File]::ReadAllBytes($file.FullName))
    }catch{return $null}
    finally{Close-BeRunCache $run}
}

function Image-PreviewFile([byte[]]$Bytes,[string]$Blob,[string]$Extension){
    $gitRoot=(GitText @('rev-parse','--absolute-git-dir')).Trim()
    $parent=Get-Item -LiteralPath $gitRoot -Force
    if(!$parent.PSIsContainer -or $parent.LinkType){return ''}
    $directory=[IO.Directory]::CreateDirectory((Join-Path $parent.FullName 'blackengine-merge-previews')).FullName
    $item=Get-Item -LiteralPath $directory -Force
    if($item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){return ''}
    $path=Join-Path $directory ($Blob+$Extension)
    if(![IO.File]::Exists($path)){
        try{
            $stream=[IO.File]::Open($path,'CreateNew','Write','None')
            try{$stream.Write($Bytes)}finally{$stream.Dispose()}
        }catch [IO.IOException]{if(![IO.File]::Exists($path)){throw}}
    }
    $file=Get-Item -LiteralPath $path -Force
    if($file.LinkType -or $file.Length -ne $Bytes.Length -or
        (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -cne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes))){return ''}
    return $path
}

function Preview-Conflict($Conflict){
    $extension=[IO.Path]::GetExtension($Conflict.path).ToLowerInvariant()
    $kind='binary'
    if($extension -in '.png','.jpg','.jpeg','.bmp','.gif','.webp'){$kind='art'}
    if($extension -in '.wav','.mp3','.m4a','.ogg','.flac','.aac'){$kind='audio'}
    if($extension -ceq '.xlsx'){$kind='excel'}
    $data=@{};$text=@{};$audio=@{}
    foreach($i in 1..3){
        $blob=Read-Blob $Conflict.stages[$i] $(if($kind -in 'art','audio','excel'){16777216}else{262144})
        if($null -ne $blob){$data[$i]=$blob; $text[$i]=Text-Blob $blob}
    }
    if($kind -eq 'binary' -and $data.Count -gt 0 -and @($data.Keys | Where-Object {$null -eq $text[$_]}).Count -eq 0 -and
        $data.Count -eq $Conflict.stages.Count){$kind='text'}
    $stages=@{}
    foreach($i in $Conflict.stages.Keys){$stages[[string]$i]=$Conflict.stages[$i]}
    $record=[ordered]@{ok=$true;path=$Conflict.path;token=$Conflict.token;kind=$kind
        stages=$stages;ours=$text[2];theirs=$text[3];result='';conflicts=0;tracks=@{};images=@{};cells=@();mergeError=''}
    if($kind -eq 'text' -and $data.ContainsKey(2) -and $data.ContainsKey(3)){
        $run=New-BeRunCache
        try{
            $paths=foreach($i in 2,1,3){
                $staged=Join-Path $run.FullName "stage-$i"
                [IO.File]::WriteAllText($staged,[string]$text[$i],$utf8)
                $staged
            }
            $result=Invoke-ProjectGit (@('merge-file','--diff3','-p','-L','MINE','-L','BASE','-L','INCOMING')+$paths) (0..127)
            $record.result=$utf8.GetString($result.raw)
            $record.conflicts=$result.code
        }finally{Close-BeRunCache $run}
    }elseif($kind -eq 'audio'){
        foreach($i in 2,3){$track=Preview-Audio $data[$i] $extension;if($track){$record.tracks[[string]$i]=$track}}
    }elseif($kind -eq 'excel'){
        try{
            $merged=Merge-BeGitWorkbook $data[1] $data[2] $data[3] $null
            $record.cells=$merged.cells;$record.conflicts=$merged.conflicts
        }catch{$record.mergeError=$_.Exception.Message}
    }elseif($kind -eq 'art'){
        foreach($i in 2,3){
            if($data[$i]){$record.images[[string]$i]=Image-PreviewFile $data[$i] $Conflict.stages[$i].blob $extension}
        }
    }
    return $record
}

function Conflict-AtPath {
    $null=ProjectPath $Path
    $results=@(Conflicts $Path)
    if($results.Count -ne 1 -or $results[0].path -cne $Path){throw 'The path is no longer in conflict'}
    return $results[0]
}

$result=[ordered]@{ok=$true; action=$Action}
try {
switch($Action){
    'Status' {
        $result.status=GitText @('status','--short','--branch','--untracked-files=normal')
        $result.conflicts=@(Conflicts '' | ForEach-Object path)
        $items=(GitText @('status','--porcelain=v1','-z','--untracked-files=normal')).Split([char]0,[StringSplitOptions]::RemoveEmptyEntries)
        $result.paths=@(for($i=0;$i -lt $items.Length;++$i){
            $line=$items[$i]
            if($line.Length -lt 4){continue}
            [ordered]@{state=$line.Substring(0,2);path=$line.Substring(3)}
            if($line.Substring(0,2) -cmatch '[RC]'){++$i}
        })
    }
    'Diff' {$null=ProjectPath $Path;$result.diff=GitText @('diff','--no-ext-diff','--no-textconv','HEAD','--',$Path)}
    'Preview' {$result=Preview-Conflict (Conflict-AtPath)}
    'Resolve' {
        $target=ProjectPath $Path
        $conflict=Conflict-AtPath
        if(!$Choice -or !$Expected -or $conflict.token -cne $Expected){throw 'Conflict changed, refresh the merge preview'}
        if(@($conflict.stages.Values | Where-Object {$_.mode -cnotin '100644','100755'}).Count){throw 'Only regular files can be resolved here'}
        if($Choice -ceq 'result'){
            $preview=Preview-Conflict $conflict
            if($preview.kind -cnotin 'text','excel' -or $preview.mergeError){throw 'This file requires choosing an original side'}
            $data=$null
            if($ResultPath){
                $inputFile=Get-Item -LiteralPath $ResultPath -Force
                if($inputFile.PSIsContainer -or $inputFile.LinkType -or $inputFile.Length -gt 262144){throw 'Expected a bounded merge result file'}
                $data=[IO.File]::ReadAllBytes($inputFile.FullName)
            }
            $body=Text-Blob $data
            if($preview.kind -eq 'excel'){
                $choices=if($body){$body|ConvertFrom-Json -AsHashtable -Depth 6}else{@{}}
                if($choices -isnot [Collections.IDictionary]){throw 'Expected Excel resolution cells mapped to ours or theirs'}
                $data=Merge-BeGitWorkbook (Read-Blob $conflict.stages[1] 16777216) (Read-Blob $conflict.stages[2] 16777216) `
                    (Read-Blob $conflict.stages[3] 16777216) $choices -Write
            }elseif($null -eq $body -or $body -cmatch '(?m)^(<{7}|\|{7}|={7}|>{7})( |$)'){
                throw 'Resolve the conflict markers before staging the result'
            }
            $temp=$target+'.be-merge-'+[guid]::NewGuid().ToString('N')
            try{
                $file=[IO.File]::Open($temp,'CreateNew','Write','None')
                try{$file.Write($data);$file.Flush($true)}finally{$file.Dispose()}
                if(!$IsWindows -and [IO.File]::Exists($target)){[IO.File]::SetUnixFileMode($temp,[IO.File]::GetUnixFileMode($target))}
                [IO.File]::Move($temp,$target,$true)
            }finally{[IO.File]::Delete($temp)}
            $null=GitText @('add','--',$Path)
        }else{
            $stage=if($Choice -eq 'ours'){2}else{3}
            if($conflict.stages[$stage]){
                $null=GitText @('restore',"--$Choice",'--worktree','--',$Path)
                $null=GitText @('add','--',$Path)
            }else{$null=GitText @('rm','--force','--',$Path)}
        }
    }
    'Stage' {
        $null=ProjectPath $Path
        if(@(Conflicts $Path).Count){throw 'Use the merge panel to resolve this conflict'}
        $null=GitText @('add','--',$Path)
    }
    'Commit' {
        if(!$Message.Trim() -or $Message.Length -gt 4096 -or $Message.Contains([char]0)){throw 'Expected a commit message'}
        if(@(Conflicts '').Count){throw 'Resolve conflicts before committing'}
        $result.output=GitText @('commit','--message',$Message) @(0) 60
    }
    'Fetch' {$result.output=GitText @('fetch','--no-tags') @(0) 90}
    'Merge' {
        if(!$Ref -or $Ref.Length -gt 250 -or $Ref.StartsWith('-') -or $Ref -cmatch '[\x00-\x20\x7f]'){throw 'Expected a local or fetched Git ref'}
        $target=(GitText @('rev-parse','--verify','--end-of-options',"$Ref`^{commit}")).Trim()
        if($target -cnotmatch '\A([0-9a-f]{40}|[0-9a-f]{64})\z'){throw 'Expected Git commit ID'}
        $merged=Invoke-ProjectGit @('merge','--no-edit','--',$target) @(0,1) 60
        $result.output=$utf8.GetString($merged.raw)
        $result.conflicts=@(Conflicts '' | ForEach-Object path)
        if($merged.code -eq 1 -and !$result.conflicts.Count){throw 'Git refused to merge. Check the working tree status.'}
    }
    'Push' {$result.output=GitText @('push') @(0) 90}
}
} finally {
    if($cleanup){
        try{[IO.File]::Delete($cleanup)}catch{$result.cleanupPending=$true}
    }
}
$result | ConvertTo-Json -Depth 12 -Compress
