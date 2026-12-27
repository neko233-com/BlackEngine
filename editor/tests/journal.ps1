#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/../build/journal-$([guid]::NewGuid().ToString('N'))").FullName
$project=[IO.Directory]::CreateDirectory("$out/测试 Project").FullName
$profile=[IO.Directory]::CreateDirectory("$out/本机 目录").FullName
$logs="$profile/BlackEngine/Editor/logs"
$log="$logs/editor.log"
Push-Location -LiteralPath $root
try {
    $bin=Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Journal.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -LockedEditor -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
} finally { Pop-Location }
function Start-Probe([string]$Event,[string]$Folder=$profile) {
    $si=[Diagnostics.ProcessStartInfo]::new($bin.Exe.FullName)
    $si.Environment['LOCALAPPDATA']=$Folder
    $si.UseShellExecute=$false
    $si.CreateNoWindow=$true
    $si.ArgumentList.Add($project)
    $si.ArgumentList.Add($Event)
    return [Diagnostics.Process]::Start($si)
}
function Test-Probe([string]$Event,[int]$Expected=0,[string]$Folder=$profile) {
    $p=Start-Probe $Event $Folder
    try {
        if (!$p.WaitForExit(10000)) { $p.Kill(); throw 'Hung journal probe' }
        if ($p.ExitCode -ne $Expected) { throw "Unexpected status $($p.ExitCode), expected $Expected" }
    } finally { $p.Dispose() }
}
function Hash([string]$Path) { return (Get-FileHash -LiteralPath $Path).Hash }
Test-Probe open
if ([IO.File]::ReadAllText($log) -cnotmatch '\A\d{4}-\d\d-\d\d \d\d:\d\d:\d\d pid=\d+ event=open\r?\n\z') { throw 'Incorrect log format' }
$before=Hash $log
Test-Probe 'user-controlled text' 3
Test-Probe 'warning' 3 $project
$nested=[IO.Directory]::CreateDirectory("$project/cache").FullName
Test-Probe 'info' 3 $nested
if ([IO.Directory]::Exists("$project/BlackEngine") -or [IO.Directory]::Exists("$nested/BlackEngine")) { throw 'Wrote inside game workspace' }
if ($IsWindows) {
    $busy=[IO.File]::Open("$logs/writer.lock",'Open','ReadWrite','None')
    try { Test-Probe 'error' 3 }
    finally { $busy.Dispose() }
}
if ($before -cne (Hash $log)) { throw 'Invalid input modified log' }
$target=[IO.Directory]::CreateDirectory("$out/sentinel").FullName
$linked=[IO.Directory]::CreateDirectory("$out/linked").FullName
$linkType=if ($IsWindows) {'Junction'} else {'SymbolicLink'}
$null=New-Item -ItemType $linkType -Path "$linked/BlackEngine" -Target $target
try {
    Test-Probe open 3 $linked
    if ([IO.Directory]::Exists("$target/Editor")) { throw 'Journal followed a junction' }
} finally { Remove-Item -LiteralPath "$linked/BlackEngine" }
$null=New-Item -ItemType HardLink -Path "$target/log" -Target $log
try { Test-Probe open 3 }
finally { Remove-Item -LiteralPath "$target/log" }
if ($before -cne (Hash $log)) { throw 'Journal followed a hard link' }
Test-Probe 'started:build' 3
Test-Probe 'started:error' 3
if ($before -cne (Hash $log)) { throw 'Unconfirmed launch rolled the journal' }
Test-Probe error
if (Test-Path "$logs/editor.1.log") { throw 'Failure discarded the previous session' }
foreach ($event in 'play','live','duo') {
    $old=Hash $log
    Test-Probe "started:$event"
    $rows=[IO.File]::ReadAllLines($log)
    if ($rows.Count -ne 1 -or !$rows[0].EndsWith(" event=$event") -or (Hash "$logs/editor.1.log") -cne $old) {
        throw "Invalid session rollover for $event"
    }
}
$null=New-Item -ItemType HardLink -Path "$target/archive" -Target "$logs/editor.1.log"
try {
    $old=Hash $log
    Test-Probe 'started:play' 3
    if ((Hash $log) -cne $old) {throw 'Unsafe archive caused a partial rotation'}
} finally {Remove-Item -LiteralPath "$target/archive"}
$file=[IO.File]::Create($log)
$line=[Text.Encoding]::ASCII.GetBytes('record'.PadRight(126,'.')+[char]13+[char]10)
try { for ($i=0;$i -lt 40960;++$i) { $file.Write($line) } }
finally { $file.Dispose() }
$full=Hash $log
Test-Probe build
if ((Get-Item -LiteralPath "$logs/editor.1.log").Length -ne 5MB -or (Hash "$logs/editor.1.log") -ne $full) { throw 'Size rollover failed' }
Copy-Item -LiteralPath "$logs/editor.1.log" -Destination "$out/full-volume.log"
$history=[Collections.Generic.List[string]]::new()
foreach ($tag in 'play','live','stop','toolbar','import','reload','duo','save','close') {
    $history.Insert(0,(Hash $log))
    [IO.File]::SetLastWriteTime($log,[DateTime]::Today.AddDays(-1))
    Test-Probe $tag
    if ((Hash "$logs/editor.1.log") -ne $history[0]) { throw 'Local date rollover failed' }
}
if (@(Get-ChildItem -LiteralPath $logs -File -Filter '*.log').Count -ne 8) { throw 'Archive count mismatch' }
foreach ($i in 1..7) { if ((Hash "$logs/editor.$i.log") -ne $history[$i-1]) { throw 'Archive order mismatch' } }
$children=@(1..12 | ForEach-Object { Start-Probe info })
$accepted=0
foreach ($p in $children) {
    try {
        if (!$p.WaitForExit(10000)) { $p.Kill(); throw 'Hung concurrent writer' }
        if ($p.ExitCode -eq 0) { ++$accepted }
        elseif ($p.ExitCode -ne 3) { throw "Unexpected exit $($p.ExitCode)" }
    } finally { $p.Dispose() }
}
$lines=[IO.File]::ReadAllLines($log)
if (!$accepted -or $lines.Count -ne 1+$accepted -or @($lines -cnotmatch '^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d pid=\d+ event=(close|info)$').Count) {
    throw 'Concurrent writer corruption'
}
$prior=$env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA=$profile
    $be="$root/../tools/be.ps1"
    $archive=& $be editor log --archive 1 | ConvertFrom-Json
    if ($archive.file -cne 'editor.1.log' -or $archive.lines.Count -ne 1 -or $archive.lines[0] -notmatch 'event=save$') {
        throw 'Explicit archive selection failed'
    }
    [IO.File]::AppendAllText($log,("event=info`n"*200))
    Test-Probe warning
    Test-Probe stop
    $page=& $be editor log | ConvertFrom-Json
    if ($page.file -cne 'editor.log' -or !$page.hasOlder -or $page.lines.Count -ne 20 -or $page.lines[-1] -notmatch 'event=stop$') {
        throw 'Default log view must contain the last 20 events only'
    }
    $one=& $be editor log --tail 1 --skip 1 | ConvertFrom-Json
    if ($one.lines.Count -ne 1 -or $one.lines[0] -notmatch 'event=warning$') {throw 'Log page offset failed'}
    Test-Probe 'started:play'
    $page=& $be editor log | ConvertFrom-Json
    if ($page.hasOlder -or $page.lines.Count -ne 1 -or $page.lines[0] -notmatch 'event=play$') {throw 'Prior session leaked'}
    $rejected=0
    foreach ($bad in '--tail 0','--tail 201','--archive 8','--skip -1','--tail 2 --tail 3') {
        $argv=$bad.Split(' ')
        try { $null=& $be editor log @argv } catch { $rejected++ }
    }
    if ($rejected -ne 5) {throw 'Invalid log paging options accepted'}
} finally { $env:LOCALAPPDATA=$prior }
"PASS editor journal 5 MiB, 9 dates, 7 archives, $accepted of 12 concurrent records committed, session rollover, link protection and bounded CLI pages. $out"

# Drive the native workspace state, including failed compilation, a solo
# launch and two seats arriving independently. No game code is executed.
$demo=Join-Path $out 'game'
$local=[IO.Directory]::CreateDirectory("$out/play-profile").FullName
$engine=Split-Path $root
$null=& "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $demo
[IO.File]::WriteAllText("$demo/.editor-disposable",'test')
Push-Location -LiteralPath $root
try {
    $play=Invoke-BeBuildBin -Wang $Wang -Entry 'tests/JournalPlay.wang' -OutDir "$out/play" -Root $root -LockedEditor -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300 -SlotWaitSeconds 30
} finally {Pop-Location}
Push-Location -LiteralPath $demo
try {
    $env:LOCALAPPDATA=$local
    Invoke-BeProcess $play.Exe.FullName @($demo,$engine) 45 -EditorShell
    foreach ($pair in @(@('editor.log','duo,warning'),@('editor.1.log','play,info'),@('editor.2.log','open,error'))) {
        $events=[IO.File]::ReadAllLines("$local/BlackEngine/Editor/logs/$($pair[0])") -replace '^.* event=',''
        if (($events -join ',') -cne $pair[1]) {throw "Incorrect session history in $($pair[0]): $events"}
    }
} finally { $env:LOCALAPPDATA=$prior;Pop-Location }
'PASS workspace failure preserves history, solo and Duo roll once each'
