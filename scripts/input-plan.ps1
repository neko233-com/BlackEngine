#requires -Version 7.5
# This parser is the boundary between user-authored TSV and the hidden
# Studio client. Never pass a window handle, project path or arbitrary key.
. "$PSScriptRoot/guard.ps1"

function Test-BeInputLine([string]$Line) {
    if ($Line -cmatch '\A(tap|drag|move|release)\t([0-9]{1,4})\t([0-9]{1,4})(?:\t([0-9]{1,4})\t([0-9]{1,4}))?\z') {
        if ([int]$Matches[2] -ge 1920 -or [int]$Matches[3] -ge 1080) { return $false }
        if ($Matches[1] -cne 'drag') { return !$Matches.ContainsKey(4) }
        return $Matches.ContainsKey(4) -and [int]$Matches[4] -lt 1920 -and [int]$Matches[5] -lt 1080
    }
    if ($Line -cmatch '\A(?:type|preedit|commit|expect\t(?:query|preedit))\t([^\p{Cc}\p{Zl}\p{Zp}]+)\z') {
        return @($Matches[1].EnumerateRunes()).Count -le 96
    }
    if ($Line -cmatch '\Aexpect\t(?:anchor|caret)\t(0|[1-9][0-9]?)\z') { return [int]$Matches[1] -le 48 }
    if ($Line -cmatch '\Aexpect\t(sidebar|inspector|bottom)\t(0|[1-9][0-9]{0,3})\z') {
        if ($Matches[1] -ceq 'bottom') { return [int]$Matches[2] -le 1080 }
        return [int]$Matches[2] -le 1920
    }
    return $Line -cmatch '\Apress\tsplit:(?:7|10|13)\z' -or
        $Line -cmatch '\Aclick\t(?:command:(?:7|14|15|16|17|20|21|24)|select:(?:0|[1-9][0-9]{0,8}))\z' -or
        $Line -cmatch '\Aexpect\t(?:gesture\t(?:none|split)|tab\t(?:Project|Console|Extensions|Lighting|Material)|mode\t(?:edit|play)|selected\t(?:-1|0|[1-9][0-9]{0,8}))\z' -or
        $Line -cmatch '\A(?:blur|capture|cancel|click\t(?:search|clear))\z' -or
        $Line -cmatch '\Akey\t(?:(?:shift\+)?(?:Home|End|Left|Right)|Backspace|Delete|Escape|Tab|Enter|F1|F2|ctrl\+[afzy])\z' -or
        $Line -cmatch '\Aexpect\t(?:empty\t(?:true|false)|focus\t(?:search|none)|composition\t(?:active|none)|preset\t(?:studio|admin))\z'
}

function Read-BeInputSteps([string]$Steps) {
    $item=Get-Item -LiteralPath $Steps
    if ($item -isnot [IO.FileInfo] -or $item.LinkType -or $item.Extension -ine '.tsv') { throw 'Expected a regular input TSV' }
    $stream=$item.OpenRead()
    try {
        if ($stream.Length -lt 1 -or $stream.Length -gt 32768) { throw 'Expected 1..32768 input bytes' }
        $bytes=[byte[]]::new($stream.Length)
        $stream.ReadExactly($bytes)
    } finally { $stream.Dispose() }
    $body=[Text.UTF8Encoding]::new($false,$true).GetString($bytes).Replace("`r`n","`n")
    if ($body.EndsWith("`n")) { $body=$body.Substring(0,$body.Length-1) }
    $lines=$body.Split([char]10)
    if ($lines.Length -gt 128) { throw 'Expected at most 128 instructions' }
    $checks=0
    $captures=0
    $held=$false
    for ($i=0;$i -lt $lines.Length;$i++) {
        if (!(Test-BeInputLine $lines[$i])) { throw "Invalid input instruction at line $($i+1)" }
        $op=$lines[$i].Split([char]9)[0]
        if ($op -ceq 'press') {
            if ($held) { throw "Nested press at line $($i+1)" }
            $held=$true
        } elseif ($op -cin 'move','release') {
            if (!$held) { throw "No pressed splitter at line $($i+1)" }
            if ($op -ceq 'release') { $held=$false }
        } elseif ($held) {
            if ($lines[$i] -cin 'blur',"key`tEscape") { $held=$false }
            elseif ($op -cnotin 'expect','capture' -and $lines[$i] -cnotin "key`tF1","key`tF2") {
                throw "Expected move, release, cancel or observation at line $($i+1)"
            }
        }
        if ($lines[$i].StartsWith("expect`t")) { $checks++ }
        if ($lines[$i] -ceq 'capture') { $captures++ }
    }
    if ($held) { throw "Missing release, Escape or blur at end of plan" }
    if (!$checks -or !$captures -or $captures -gt 12) { throw 'Include an assertion and 1..12 captures' }
    return @{lines=$lines;body=$body;sha=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes));checks=$checks;captures=$captures}
}

function New-BeInputRunner([string]$Bin) {
    $root=Split-Path $PSScriptRoot
    Push-Location -LiteralPath $root
    try {
        Invoke-BeBuildBin -Wang (Get-Wang) -Entry 'src/editor/Desktop.wang' -OutDir $Bin -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 240 | Out-Null
        $exe=Join-Path $Bin (Get-BeExecutableName 'blackengine')
        return (Get-Item -LiteralPath $exe).FullName
    } finally { Pop-Location }
}

function Invoke-BeInputCase($Plan,[string]$Exe,[string]$Directory) {
    $path=(New-Item -ItemType Directory -Path $Directory -ErrorAction Stop).FullName
    [IO.File]::WriteAllText("$path/input-owner.txt",'BlackEngine Studio isolated input')
    [IO.File]::WriteAllText("$path/steps.tsv",$Plan.body)
    Push-Location -LiteralPath $path
    try { Invoke-BeProcess $Exe @('--mode','input') 120 | Out-Null } finally { Pop-Location }
    $r=Get-Content -LiteralPath "$path/result.json" -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable -DateKind String
    if ($r.schema -cne 'blackengine.studio-input/1' -or !$r.closed -or $r.steps -ne $r.trace.Count -or
        $r.steps -lt 1 -or $r.steps -gt $Plan.lines.Length -or $r.frames.Count -lt 1 -or
        ($r.ok -and ($r.failedStep -or $r.checks -ne $Plan.checks -or $r.steps -ne $Plan.lines.Length -or $r.frames.Count -ne $Plan.captures)) -or
        (!$r.ok -and (!$r.reason -or $r.failedStep -ne $r.steps))) { throw 'Incomplete Studio input evidence' }
    $r.planSha256=$Plan.sha
    $r.plan=$Plan.lines
    $i=0
    $frame=0
    foreach ($row in $r.trace) {
        $i++
        $line=$Plan.lines[$i-1]
        if ($row.step -ne $i -or $row.op -cne $line.Split([char]9)[0]) { throw "Unexpected Studio input step $i" }
        if ($line -cne 'capture' -and $i -ne $r.failedStep) { continue }
        $name="step-$i.png"
        if ($row.image -cne $name -or $r.frames[$frame] -cne $name -or !$row.hits.Count) { throw "Incomplete frame $i" }
        $frame++
        $image=Get-Item -LiteralPath "$path/$name"
        if ($image.LinkType -or $image.Length -lt 1024 -or $image.Length -gt 10MB) { throw "Invalid frame $i" }
        $header=[byte[]]::new(24)
        $stream=$image.OpenRead()
        try { $stream.ReadExactly($header) } finally { $stream.Dispose() }
        if ([Convert]::ToHexString($header) -cne '89504E470D0A1A0A0000000D494844520000078000000438') { throw "Expected 1920x1080 frame $i" }
        $row.imageSha256=(Get-FileHash -LiteralPath $image.FullName).Hash.ToLowerInvariant()
    }
    if ($frame -ne $r.frames.Count) { throw 'Unexpected extra Studio frames' }
    return $r
}

function Publish-BeInputCase($Result,[string]$Directory) {
    $root=Split-Path $PSScriptRoot
    $json=ConvertTo-Json -InputObject $Result -Depth 10 -Compress -EscapeHandling EscapeHtml
    $template=[IO.File]::ReadAllText("$root/tools/input-report.html")
    if (!$template.Contains('__BE_DATA__')) { throw 'Incomplete input report template' }
    $html=$template.Replace('__BE_DATA__',$json)
    $digest=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($html)))
    $folder=$root
    foreach ($part in 'build','input',$digest.Substring(0,24)) {
        $folder=Join-Path $folder $part
        $item=[IO.DirectoryInfo]::new($folder)
        if (!$item.Exists) { $item.Create() }
        $item.Refresh()
        if ($item.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {throw 'Linked Studio evidence folder'}
    }
    foreach ($name in @($Result.frames)+@('report.json','index.html')) {
        $data=switch ($name) {
            'report.json' { ,([Text.Encoding]::UTF8.GetBytes($json)) }
            'index.html' { ,([Text.Encoding]::UTF8.GetBytes($html)) }
            default { ,([IO.File]::ReadAllBytes("$Directory/$name")) }
        }
        $dest="$folder/$name"
        if ([IO.File]::Exists($dest)) {
            $item=Get-Item -LiteralPath $dest
            if ($item.LinkType -or $item.Length -ne $data.Length -or
                (Get-FileHash -LiteralPath $dest).Hash -cne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data))) {
                throw 'Evidence collision, existing files preserved'
            }
        } else {
            $file=[IO.File]::Open($dest,'CreateNew','Write','None')
            try { $file.Write($data) } finally { $file.Dispose() }
        }
    }
    return $folder
}

# Verify captured pointer positions and message delivery independently of
# expect rows. Legacy text-only evidence has no workspace state.
function Test-BePointerTrace($Rows,$Lines,[int]$FailedStep) {
    $hasState=$Rows[0].Contains('gesture')
    $held=''
    for ($i=0;$i -lt $Rows.Count;$i++) {
        $step=$i+1
        $row=$Rows[$i]
        $parts=$Lines[$i].Split([char]9)
        $op=$parts[0]
        if (!$hasState) {
            if ($row.Contains('gesture') -or $op -cin 'press','move','release' -or
                ($op -ceq 'click' -and $parts[1] -cnotin 'search','clear')) { throw "Missing workspace state at step $step" }
            continue
        }
        foreach ($key in 'pointerX','pointerY','sidebar','inspector','bottom','selected','events','messages') {
            if ($row[$key] -isnot [long] -and $row[$key] -isnot [int]) { throw "Invalid workspace number at step $step" }
        }
        if ($row.mode -cnotin 'play','edit' -or $row.tab -cnotin 'Project','Console','Extensions','Lighting','Material' -or
            $row.sidebar -lt 125 -or $row.sidebar -gt 1414 -or $row.inspector -lt 256 -or $row.inspector -gt 960 -or
            ($row.preset -ceq 'admin' -and $row.bottom -ne 0) -or
            ($row.preset -ceq 'studio' -and ($row.bottom -lt 90 -or $row.bottom -gt 830))) {
            throw "Invalid workspace state at step $step"
        }
        if ($step -eq $FailedStep) { continue }
        if ($op -cin 'press','click','move','release','tap','drag') {
            $required=if ($op -ceq 'drag') {3} elseif ($op -cin 'click','tap') {2} else {1}
            if ($row.events -lt $required -or $row.messages -lt $required -or
                $row.pointerX -lt 0 -or $row.pointerX -ge 1920 -or $row.pointerY -lt 0 -or $row.pointerY -ge 1080 -or
                ($op -cin 'click','press' -and $row.target -cne $parts[1]) -or
                ($op -cin 'tap','drag','move','release' -and ($row.pointerX -ne [int]$parts[-2] -or $row.pointerY -ne [int]$parts[-1])) -or
                ($op -cin 'move','release' -and $row.target -cne $held)) {
                throw "Invalid pointer evidence at step $step"
            }
        } elseif ($row.pointerX -ne -1 -or $row.pointerY -ne -1 -or $row.target -cne '') {
            throw "Unexpected pointer at step $step"
        }
        if ($op -ceq 'press') { $held=$parts[1] }
        if ($op -cin 'release','blur' -or $Lines[$i] -ceq "key`tEscape") { $held='' }
        $expected=if ($held) {'split'} else {'none'}
        if ($row.gesture -cne $expected) { throw "Incorrect pointer capture at step $step" }
    }
}

# Recheck archived evidence without starting Wang or opening a window.
# A plan hash binds exact bytes. Each frame name is derived from the step.
function Test-BeInputEvidence([string]$Steps,[string]$Report) {
    $plan=Read-BeInputSteps $Steps
    Test-BeInputReport $plan $Report
}
function Test-BeInputReport($Plan,[string]$Report) {
    $item=Get-Item -LiteralPath $Report
    if ($item -isnot [IO.FileInfo] -or $item.LinkType -or $item.Extension -ine '.json' -or $item.Length -gt 4MB) {
        throw 'Expected a regular native input report'
    }
    $r=Get-Content -LiteralPath $item.FullName -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable -DateKind String
    if ($r.schema -cne 'blackengine.studio-input/1' -or $r.planSha256 -cne $plan.sha -or
        $r.ok -isnot [bool] -or $r.closed -isnot [bool] -or !$r.closed -or
        $r.steps -lt 1 -or $r.steps -gt $plan.lines.Count -or $r.steps -ne $r.trace.Count -or
        !([string]($r.plan -join "`n")).Equals($plan.body,[StringComparison]::Ordinal) -or
        ($r.ok -and ($r.failedStep -ne 0 -or $r.steps -ne $plan.lines.Count -or $r.reason -cne '')) -or
        (!$r.ok -and (!$r.reason -or $r.failedStep -ne $r.steps))) { throw 'Report is incomplete or belongs to a different plan' }
    Test-BePointerTrace $r.trace $plan.lines $r.failedStep
    $hashes=[Collections.Generic.List[string]]::new()
    $checks=0
    for ($i=0;$i -lt $r.steps;$i++) {
        $row=$r.trace[$i]
        $parts=$plan.lines[$i].Split([char]9)
        $step=$i+1
        if ($row.step -ne $step -or $row.op -cne $parts[0] -or $row.focus -cnotin 'search','none' -or
            $row.preset -cnotin 'studio','admin' -or $row.events -lt 0 -or $row.messages -lt 0) {
            throw "Step $step does not match the plan"
        }
        if ($parts[0] -ceq 'expect') {
            $checks++
            $value=switch -CaseSensitive ($parts[1]) {
                'empty' { if ($row.query -ceq '') {'true'} else {'false'} }
                'composition' { if ($row.preedit -ceq '') {'none'} else {'active'} }
                default { [string]$row[$parts[1]] }
            }
            if ($r.failedStep -eq $step) {
                if ($r.reason -cne 'expectation_failed' -or !$value.Equals($r.observed,[StringComparison]::Ordinal) -or $value.Equals($parts[2],[StringComparison]::Ordinal)) {
                    throw "Inconsistent failure at step $step"
                }
            } elseif (!$value.Equals($parts[2],[StringComparison]::Ordinal)) { throw "Inconsistent assertion at step $step" }
        }
        if ($parts[0] -cne 'capture' -and $r.failedStep -ne $step) {
            if ($row.Contains('image') -or $row.Contains('imageSha256')) { throw "Unexpected screenshot at step $step" }
            continue
        }
        $name="step-$step.png"
        if ($name -cne $row.image -or $name -cne $r.frames[$hashes.Count] -or !$row.hits.Count) { throw "Missing frame at step $step" }
        $frame=Get-Item -LiteralPath (Join-Path $item.DirectoryName $name)
        if ($frame -isnot [IO.FileInfo] -or $frame.LinkType -or $frame.Length -lt 1024 -or $frame.Length -gt 10MB) { throw "Invalid frame at step $step" }
        $hash=(Get-FileHash -LiteralPath $frame.FullName).Hash.ToLowerInvariant()
        if ($hash -cne $row.imageSha256) { throw "Changed PNG at step $step" }
        $hashes.Add($hash)
    }
    if ($checks -ne $r.checks -or $hashes.Count -ne $r.frames.Count -or !$hashes.Count) { throw 'Invalid evidence totals' }
    $digest=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::ASCII.GetBytes(($hashes -join ''))))
    return [ordered]@{ok=$r.ok;verified=$true;planSha256=$plan.sha;checks=$checks;frames=$hashes.Count;
        framesSha256=$digest;frame_hash=[Convert]::ToInt64($digest.Substring(0,15),16).ToString([Globalization.CultureInfo]::InvariantCulture);
        failedStep=$r.failedStep;reason=$r.reason;observed=$r.observed}
}
