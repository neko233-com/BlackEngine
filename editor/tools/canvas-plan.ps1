#requires -Version 7.7
# Loaded only by test-editor-contract.ps1. All actions target the recording
# backend in isolated copies of the fixture. Project code is never copied.
function Get-CanvasPlanBytes([string]$File,[int]$Limit) {
    $item=Get-Item -LiteralPath $File
    if ($item.PSIsContainer -or $item.LinkType -or !$item.Length -or $item.Length -gt $Limit) { throw "Invalid plan input $File" }
    $p=$item.Directory
    while($p){if($p.LinkType){throw 'Linked plan input directory'};$p=$p.Parent}
    $stream=$item.OpenRead()
    try {
        if($stream.Length -gt $Limit){throw 'Plan input exceeds byte limit'}
        $bytes=[byte[]]::new($stream.Length)
        $stream.ReadExactly($bytes)
        return ,$bytes
    } finally {$stream.Dispose()}
}
function Get-CanvasDigest([byte[]]$Bytes) {
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}
function Test-CanvasInstruction([string]$Line) {
    # Parent IDs must precede their children. With 256 elements the last
    # possible parent is 254, while the final root can be sibling 255.
    if($Line -cmatch '\Aexpect\t(parent|sibling)\t(-1|0|[1-9][0-9]{0,2})\z'){
        $index=[int]$Matches[2]
        if($Matches[1] -ceq 'parent'){return $index -ge -1 -and $index -le 254}
        return $index -ge 0 -and $index -le 255
    }
    return $Line -cmatch '\Aclick\t(row:[0-9]{1,3}|field:(x|y|w|h|color|label|background|radius)|undo|redo|snap|fit|pan|duplicate|child|panel|button|text|earlier|later|yes|no)\z' -or
           $Line -cmatch '\Atype\t[ -~]{1,96}\z' -or
           $Line -cmatch '\Aexpect\t(selected|layers|kind|x|y|w|h|color|label|radius|background|undo)\t[ -~]{1,96}\z' -or
           $Line -cmatch '\A(tap(\t[0-9]{1,4}){2}|drag(\t[0-9]{1,4}){4})\z'
}
function Read-CanvasPlan([string]$Root,[string]$Group,[string]$Asset,[string]$Steps) {
    $rootPath=(Get-Item -LiteralPath $Root).FullName
    $pm=(Get-Item -LiteralPath "$PSScriptRoot/../../build/pm/blackengine-PM.exe").FullName
    $query=@('--project',$rootPath,'--agent','--section','acceptance','--group',$Group)
    $spec=Invoke-BeProcess $pm $query 30 | ConvertFrom-Json
    if(!$spec.ok -or $spec.pending.Count -lt 1 -or $spec.pending.Count -gt 16){throw 'Expected 1 to 16 planned cases'}
    $source=Get-CanvasPlanBytes $Asset 32768
    $raw=Get-CanvasPlanBytes $Steps 32768
    $revision=Get-CanvasDigest ([Text.Encoding]::ASCII.GetBytes((Get-CanvasDigest $source)+(Get-CanvasDigest $raw)))
    if($spec.version -cne $revision){throw "Canvas and step file version is $revision. Review both inputs against the plan."}
    $instructions=[Text.UTF8Encoding]::new($false,$true).GetString($raw).Replace("`r`n","`n")
    $cases=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $current=$null
    foreach ($line in $instructions.TrimEnd([char]10).Split([char]10)){
        if($line -cmatch '^case\t([A-Za-z0-9_.-]{1,64})\t([A-Za-z0-9_.-]{1,64})$'){
            $current=[Collections.Generic.List[string]]::new()
            $cases.Add("$($Matches[1])/$($Matches[2])",$current)
            continue
        }
        if($null -eq $current -or $current.Count -ge 64){throw 'Expected case header or exceeded 64 steps'}
        if(!(Test-CanvasInstruction $line)){throw 'Invalid canvas instruction'}
        $current.Add($line)
    }
    if($cases.Count -ne $spec.pending.Count){throw 'Step file and PM group have different case counts'}
    foreach ($task in $spec.pending) {
        $key="$($task.task)/$($task.case)"
        if(!$cases.ContainsKey($key) -or !$cases[$key].Count -or $cases[$key][-1] -cnotmatch '^expect\t'){
            throw "Each PM case requires a final assertion. Check $key"
        }
    }
    return @{pm=$pm;query=$query;spec=$spec;source=$source;cases=$cases}
}
function Invoke-CanvasPlan($Plan,[string]$Sandbox,[string]$Fixture,[string]$Output,[switch]$Hardware) {
    $spec=$Plan.spec
    $lines=[Collections.Generic.List[string]]::new()
    $lines.Add("BECHECK1`t$($spec.version)`t$($spec.revision)`t$($spec.planRevision)")
    [void](New-Item -ItemType Directory -Path $Output)
    $number=0
    foreach ($task in $spec.pending){
        $number++
        $name="case-$number"
        $workspace="$Sandbox/$name"
        Copy-Item -LiteralPath $Fixture -Destination $workspace -Recurse
        $steps=$Plan.cases["$($task.task)/$($task.case)"]
        [IO.File]::WriteAllBytes("$workspace/assets/Station.canvas",$Plan.source)
        [IO.File]::WriteAllText("$workspace/gesture.tsv",($steps -join "`n"))
        $saved=@{}
        $profile=[IO.Directory]::CreateDirectory("$Sandbox/profile/$name")
        $log="$Sandbox/$name.log"
        try {
            foreach($var in 'LOCALAPPDATA','APPDATA','USERPROFILE'){
                $saved[$var]=[Environment]::GetEnvironmentVariable($var)
                [Environment]::SetEnvironmentVariable($var,$profile.FullName)
            }
            $arguments=@($workspace,'1920','1080','plan')
            if($Hardware){$arguments+='canvas-gpu'}
            Invoke-BeProcess "$Sandbox/bin/EditorReplay.exe" $arguments 90 |
                Set-Content -LiteralPath $log -Encoding utf8
        } catch {
            if(Test-Path -LiteralPath $log){Get-Content -LiteralPath $log -Tail 5 | Write-Warning}
            throw
        } finally {
            foreach($var in $saved.Keys){[Environment]::SetEnvironmentVariable($var,$saved[$var])}
        }
        $trace=[IO.File]::ReadAllLines($log)
        $start=[Array]::IndexOf($trace,'@frame case')+1
        $hits=[Array]::IndexOf($trace,'@hits')
        $end=[Array]::IndexOf($trace,'@end')
        if($start -le 0 -or $hits -lt $start+60 -or $end -le $hits -or $end -ne $trace.Count-2 -or
            $trace[-1] -cnotmatch '^@case (.+)$'){throw 'Incomplete canvas case'}
        $data=ConvertFrom-Json -InputObject $Matches[1]
        if($data.textureHash -cnotmatch '^-?[0-9]+$' -or $data.conflict -or $data.gesture){throw 'Missing a stable canvas sample'}
        if($data.render.error -or ($Hardware -and ($data.render.backend -cne 'wgl' -or
            !$data.render.renderer -or $data.render.frames -lt 1 -or $data.render.readbacks -ne $data.render.frames)) -or
            (!$Hardware -and $data.render.backend -cne 'software')){throw 'Canvas render evidence unavailable'}
        $detail=[ordered]@{task=$task.task;case=$task.case;state=$data;events=@($trace[0..($start-2)] | Where-Object { $_ -cmatch '^@event ' })}
        if($data.failedStep){
            if($data.failedStep -lt 1 -or $data.failedStep -gt $steps.Count -or !$data.reason){throw 'Invalid step failure'}
            $detail.instruction=$steps[$data.failedStep-1]
        }
        [IO.File]::WriteAllLines("$Sandbox/$name.tsv",$trace[$start..($hits-1)])
        [IO.File]::WriteAllLines("$Output/$name.hits.tsv",$trace[($hits+1)..($end-1)])
        $null=& "$PSScriptRoot/render-ui-frame.ps1" -ContractFonts -Trace "$Sandbox/$name.tsv" -Output "$Output/$name.png"
        $detail.image="$name.png"
        $detail.imageSHA256=(Get-FileHash -LiteralPath "$Output/$name.png").Hash
        $detail | ConvertTo-Json -Depth 6 -Compress | Set-Content -LiteralPath "$Output/$name.json"
        $result=if(!$data.failedStep -and $data.checks -gt 0 -and !$data.error){'pass'}else{'fail'}
        $lines.Add("result`t$($spec.group)`t$($task.task)`t$($task.case)`t$result`t$($data.textureHash)`t$name.json")
    }
    $results="$Output/results.tsv"
    [IO.File]::WriteAllLines($results,$lines)
    $report=Invoke-BeProcess $Plan.pm ($Plan.query+@('--results',$results)) 30
    $report | Set-Content -LiteralPath "$Output/acceptance.json"
    $report
    if(!($report | ConvertFrom-Json).ready){throw 'Canvas acceptance failed. Inspect acceptance.json.'}
}
